--!strict
-- The "Construir" tab of the Mochila: recipes from Data/items.json for one
-- station at a time (by hand, workbench, furnace, laboratory, launch pad).
-- Each recipe shows its ingredients (have/need, green or red), the sciences
-- it needs (with a hint of how to learn them) and a "Construir" button.
-- The server checks everything again ("Crafting.Craft", itemId).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))

local Client = script.Parent.Parent
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local Describe = require(script.Parent:WaitForChild("Describe"))
local Icons = require(script.Parent:WaitForChild("Icons"))
local InventoryState = require(script.Parent:WaitForChild("InventoryState"))
local KnowledgeState = require(script.Parent:WaitForChild("KnowledgeState"))

local ROW_HEIGHT = 92
local CHIP_HEIGHT = 40
local CRAFT_DEBOUNCE = 0.25

local STATION_ICONS: { [string]: string } = {
	mao = "✋",
	bancada = "🔨",
	fornalha = "🔥",
	laboratorio = "🧪",
	estaleiro = "🚀",
}

type Row = {
	frame: Frame,
	name: TextLabel,
	ingredients: TextLabel,
	note: TextLabel,
	button: TextButton,
}

local CraftingPanel = {}

local root: Frame? = nil
local list: ScrollingFrame? = nil
local hint: TextLabel? = nil
local chips: { [string]: TextButton } = {}
local rows: { [string]: Row } = {}
local selectedStation = "mao"
local nearby: { [string]: boolean } = { mao = true }
local craftRemote: RemoteEvent? = nil
local lastCraft = 0
local firstButton: GuiObject? = nil

local GOOD_HEX = "#82E696"
local BAD_HEX = "#FF7882"

local function ingredientsText(item: GameData.Item): (string, boolean)
	local parts = {}
	local enough = true
	for id, need in item.ingredients do
		local have = InventoryState.count(id)
		local color = if have >= need then GOOD_HEX else BAD_HEX
		if have < need then
			enough = false
		end
		table.insert(
			parts,
			`<font color="{color}">{GameData.displayName(id)} {math.min(have, 999)}/{need}</font>`
		)
	end
	table.sort(parts)
	return table.concat(parts, "  ·  "), enough
end

local function missingScience(item: GameData.Item): GameData.Science?
	for _, scienceId in item.requires do
		if not KnowledgeState.knows(scienceId) then
			return GameData.sciences[scienceId]
		end
	end
	return nil
end

local function onCraft(itemId: string)
	local remote = craftRemote
	local now = os.clock()
	if not remote or now - lastCraft < CRAFT_DEBOUNCE then
		return
	end
	lastCraft = now
	remote:FireServer(itemId)
end

local function makeRow(item: GameData.Item, parent: Instance): Row
	local frame = Theme.panel(`Recipe_{item.id}`, UDim2.new(1, -8, 0, ROW_HEIGHT), parent)
	frame.BackgroundColor3 = Theme.Colors.PanelLight
	frame.BackgroundTransparency = 0.3

	local icon = Icons.make(item.id, UDim2.fromOffset(56, 56), frame)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)

	local name = Theme.label("Name", item.name, UDim2.new(1, -200, 0, 26), frame)
	name.Position = UDim2.fromOffset(76, 6)
	name.TextXAlignment = Enum.TextXAlignment.Left

	local ingredients = Theme.label("Ingredients", "", UDim2.new(1, -200, 0, 26), frame)
	ingredients.Position = UDim2.fromOffset(76, 34)
	ingredients.TextXAlignment = Enum.TextXAlignment.Left
	ingredients.RichText = true
	ingredients.Font = Theme.BodyFont

	local note = Theme.label("Note", "", UDim2.new(1, -200, 0, 24), frame)
	note.Position = UDim2.fromOffset(76, 62)
	note.TextXAlignment = Enum.TextXAlignment.Left
	note.TextColor3 = Theme.Colors.TextSoft
	note.Font = Theme.BodyFont

	local button = Theme.button("Craft", "Construir", UDim2.fromOffset(110, 44), frame)
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -10, 0.5, 0)
	button.Activated:Connect(function()
		if button.Active then
			onCraft(item.id)
		end
	end)

	return {
		frame = frame,
		name = name,
		ingredients = ingredients,
		note = note,
		button = button,
	}
end

-- Ready first, then missing ingredients, then locked by a science.
local function sortKey(item: GameData.Item): number
	local _, enough = ingredientsText(item)
	local locked = missingScience(item) ~= nil
	local group = if locked then 2 elseif enough and nearby[item.station] then 0 else 1
	return group * 100 + item.tier
end

function CraftingPanel.refresh()
	local scroller = list
	if not scroller then
		return
	end
	local rootPart = CharacterState.root
	nearby = if rootPart then Describe.stationsNear(rootPart.Position) else { mao = true }

	for stationId, chip in chips do
		local selected = stationId == selectedStation
		chip.BackgroundColor3 = if selected
			then Theme.Colors.Accent
			elseif nearby[stationId] then Theme.Colors.AccentBlue
			else Theme.Colors.Locked
		chip.TextTransparency = if nearby[stationId] or selected then 0 else 0.3
	end

	local label = hint
	if label then
		if selectedStation == "mao" then
			label.Text = "Coisas que você faz com as mãos, em qualquer lugar."
		elseif nearby[selectedStation] then
			label.Text = `Você está perto: {Describe.stationName(selectedStation)} ✔`
		else
			label.Text =
				`Chegue perto de: {Describe.stationName(selectedStation)} para construir estas.`
		end
	end

	local recipes = GameData.recipesAt(selectedStation)
	table.sort(recipes, function(a, b)
		local ka, kb = sortKey(a), sortKey(b)
		if ka ~= kb then
			return ka < kb
		end
		return a.name < b.name
	end)

	for _, row in rows do
		row.frame.Visible = false
	end
	firstButton = nil
	for order, item in recipes do
		local row = rows[item.id]
		if not row then
			row = makeRow(item, scroller)
			rows[item.id] = row
		end
		row.frame.LayoutOrder = order
		row.frame.Visible = true

		local text, enough = ingredientsText(item)
		row.ingredients.Text = text
		local science = missingScience(item)
		local atStation = nearby[item.station] == true
		if science then
			-- First line only: the requirements line would not fit.
			local how = string.match(Describe.howToLearn(science), "^[^\n]+") or ""
			row.note.Text = `🔒 Aprenda {science.name}: {how}`
		elseif not atStation then
			row.note.Text = `📍 Precisa de: {Describe.stationName(item.station)}`
		elseif item.category == "estacao" then
			row.note.Text = "🏗️ Fica no chão, na sua frente."
		else
			row.note.Text = item.description
		end
		local ready = science == nil and atStation and enough
		row.button.Active = ready
		row.button.AutoButtonColor = ready
		row.button.BackgroundColor3 = if ready then Theme.Colors.Good else Theme.Colors.Locked
		row.button.Text = if science then "🔒" else "Construir"
		row.frame.BackgroundTransparency = if science then 0.55 else 0.3
		if order == 1 then
			firstButton = row.button
		end
	end
end

function CraftingPanel.setStation(stationId: string)
	if not chips[stationId] then
		return
	end
	selectedStation = stationId
	local scroller = list
	if scroller then
		scroller.CanvasPosition = Vector2.zero
	end
	CraftingPanel.refresh()
end

-- The best station to show when the menu opens: the one asked for, else a
-- station within reach, else "by hand".
function CraftingPanel.pickStation(preferred: string?)
	if preferred and chips[preferred] then
		CraftingPanel.setStation(preferred)
		return
	end
	local rootPart = CharacterState.root
	local near = if rootPart then Describe.stationsNear(rootPart.Position) else { mao = true }
	for index = #Describe.STATIONS, 1, -1 do
		local stationId = Describe.STATIONS[index]
		if near[stationId] then
			CraftingPanel.setStation(stationId)
			return
		end
	end
	CraftingPanel.setStation("mao")
end

-- A button for the gamepad to start on.
function CraftingPanel.firstSelectable(): GuiObject?
	return firstButton or chips[selectedStation]
end

function CraftingPanel.build(parent: Frame)
	craftRemote = Net.event("Crafting.Craft")

	local frame = Instance.new("Frame")
	frame.Name = "Crafting"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = parent
	root = frame

	local chipRow = Instance.new("Frame")
	chipRow.Name = "Stations"
	chipRow.BackgroundTransparency = 1
	chipRow.Size = UDim2.new(1, 0, 0, CHIP_HEIGHT)
	chipRow.Parent = frame
	local chipLayout = Instance.new("UIListLayout")
	chipLayout.FillDirection = Enum.FillDirection.Horizontal
	chipLayout.SortOrder = Enum.SortOrder.LayoutOrder
	chipLayout.Padding = UDim.new(0, 6)
	chipLayout.Parent = chipRow

	local count = #Describe.STATIONS
	for index, stationId in Describe.STATIONS do
		local chip = Theme.button(
			`Station_{stationId}`,
			`{STATION_ICONS[stationId] or ""} {Describe.stationShort(stationId)}`,
			UDim2.new(1 / count, -6, 1, 0),
			chipRow
		)
		chip.LayoutOrder = index
		chip.Activated:Connect(function()
			CraftingPanel.setStation(stationId)
		end)
		chips[stationId] = chip
	end

	local label = Theme.label("Hint", "", UDim2.new(1, 0, 0, 24), frame)
	label.Position = UDim2.fromOffset(0, CHIP_HEIGHT + 4)
	label.TextColor3 = Theme.Colors.TextSoft
	label.Font = Theme.BodyFont
	hint = label

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "Recipes"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Position = UDim2.fromOffset(0, CHIP_HEIGHT + 32)
	scroller.Size = UDim2.new(1, 0, 1, -(CHIP_HEIGHT + 32))
	scroller.CanvasSize = UDim2.new()
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.ScrollBarThickness = 8
	scroller.ScrollingDirection = Enum.ScrollingDirection.Y
	scroller.Selectable = false
	scroller.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = scroller
	list = scroller

	InventoryState.changed:Connect(function()
		if frame.Visible and frame.Parent then
			CraftingPanel.refresh()
		end
	end)
	KnowledgeState.changed:Connect(function()
		if frame.Visible and frame.Parent then
			CraftingPanel.refresh()
		end
	end)
end

function CraftingPanel.setVisible(visible: boolean)
	local frame = root
	if frame then
		frame.Visible = visible
		if visible then
			CraftingPanel.refresh()
		end
	end
end

return CraftingPanel
