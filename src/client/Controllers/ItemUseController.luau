--!strict
-- The "Usar" button (F, L1 or the touch button) uses the item in the hand:
-- it asks the server ("ItemUse.Use", itemId) and shows what the server
-- answers ("ItemUse.Effect", kind, position): hearts when healing, leaves
-- when planting, drops of water, and the scanner's highlights on the ores
-- within 60 studs for 10 seconds.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Notify = require(Client:WaitForChild("UI"):WaitForChild("Notify"))
local Gameplay = Client:WaitForChild("Gameplay")
local Effects = require(Gameplay:WaitForChild("Effects"))
local InventoryState = require(Gameplay:WaitForChild("InventoryState"))

local USE_DEBOUNCE = 0.35
local HINT_COOLDOWN = 3
local SCAN_RANGE = 60
local SCAN_SECONDS = 10
local SCAN_MAX = 25 -- Roblox draws at most 31 highlights at once

local EFFECT_COLORS: { [string]: Color3 } = {
	heal = Color3.fromRGB(255, 130, 190),
	plant = Color3.fromRGB(130, 230, 110),
	water = Color3.fromRGB(90, 170, 255),
	scan = Color3.fromRGB(110, 255, 210),
}

local ItemUseController = {}

local useRemote: RemoteEvent? = nil
local lastUse = 0
local lastHint = 0
local scanned: { Instance } = {}
local scanToken = 0

local function clearScan()
	for _, instance in scanned do
		instance:Destroy()
	end
	table.clear(scanned)
end

local function nodeCenter(node: Instance): Vector3?
	if node:IsA("Model") then
		return node:GetPivot().Position
	elseif node:IsA("BasePart") then
		return node.Position
	end
	return nil
end

local function scan()
	local root = CharacterState.root
	if not root then
		return
	end
	clearScan()
	scanToken += 1
	local token = scanToken

	local found = {}
	for _, node in CollectionService:GetTagged(Tags.OreNode) do
		if node:GetAttribute("Depleted") ~= true and node:IsDescendantOf(Workspace) then
			local center = nodeCenter(node)
			if center then
				local distance = (center - root.Position).Magnitude
				if distance <= SCAN_RANGE then
					table.insert(found, { node = node, distance = distance })
				end
			end
		end
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)

	for index = 1, math.min(#found, SCAN_MAX) do
		local node = found[index].node
		local resourceId = node:GetAttribute("Resource")
		local color = if typeof(resourceId) == "string"
			then GameData.colorOf(resourceId)
			else Color3.new(1, 1, 1)

		local highlight = Instance.new("Highlight")
		highlight.Name = "ScannerHighlight"
		highlight.Adornee = node
		highlight.FillColor = color
		highlight.FillTransparency = 0.45
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = node
		table.insert(scanned, highlight)

		if typeof(resourceId) == "string" then
			local billboard = Instance.new("BillboardGui")
			billboard.Name = "ScannerLabel"
			billboard.Adornee = node
			billboard.Size = UDim2.fromOffset(140, 30)
			billboard.StudsOffsetWorldSpace = CharacterState.up * 4
			billboard.AlwaysOnTop = true
			billboard.LightInfluence = 0
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.Text = GameData.displayName(resourceId)
			label.TextColor3 = Color3.new(1, 1, 1)
			label.TextStrokeTransparency = 0.2
			label.Parent = billboard
			billboard.Parent = node
			table.insert(scanned, billboard)
		end
	end

	if #found == 0 then
		Notify.show("Nenhum mineral por perto. Tente em outro lugar! 📡", "info")
	end
	task.delay(SCAN_SECONDS, function()
		if token == scanToken then
			clearScan()
		end
	end)
end

local function onEffect(kind: unknown, position: unknown)
	if typeof(kind) ~= "string" then
		return
	end
	if kind == "scan" then
		scan()
		return
	end
	local color = EFFECT_COLORS[kind]
	local root = CharacterState.root
	local at = if typeof(position) == "Vector3" then position elseif root then root.Position else nil
	if color and at then
		Effects.burst(at + CharacterState.up * 2, color, 20, -CharacterState.up * 0.3)
	end
end

local function use()
	local remote = useRemote
	local now = os.clock()
	if not remote or now - lastUse < USE_DEBOUNCE then
		return
	end
	local id = InventoryState.getEquipped()
	if not id then
		if now - lastHint > HINT_COOLDOWN then
			lastHint = now
			Notify.show("Escolha um item na barra (1 a 5) para usar. ✋", "info")
		end
		return
	end
	lastUse = now
	CharacterState.playAction("Lunge", 1.2)
	remote:FireServer(id)
end

function ItemUseController.start()
	InventoryState.start()
	useRemote = Net.event("ItemUse.Use")
	Net.event("ItemUse.Effect").OnClientEvent:Connect(onEffect)
	ActionInput.onBegan("UseItem", use)
end

return ItemUseController
