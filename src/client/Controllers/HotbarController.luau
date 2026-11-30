--!strict
-- The hotbar at the bottom of the screen: 5 slots with an icon, a short
-- name and the count; the selected one is highlighted and is the item in
-- the hand. Keys 1-5, D-pad left/right, or tap/click a slot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local Gameplay = Client:WaitForChild("Gameplay")
local Icons = require(Gameplay:WaitForChild("Icons"))
local InventoryState = require(Gameplay:WaitForChild("InventoryState"))
local Layout = require(Gameplay:WaitForChild("Layout"))

local SLOT_SIZE = 64 -- design units (see Layout)
local SLOT_GAP = 6
local PADDING = 6
local NAME_SECONDS = 1.6

local HOTBAR_ACTIONS: { ActionInput.Action } =
	{ "Hotbar1", "Hotbar2", "Hotbar3", "Hotbar4", "Hotbar5" }

type Slot = {
	button: TextButton,
	icon: Frame,
	count: TextLabel,
	name: TextLabel,
	key: TextLabel,
	stroke: UIStroke,
}

local HotbarController = {}

local slots: { Slot } = {}
local gui: ScreenGui? = nil
local bar: Frame? = nil
local nameLabel: TextLabel? = nil
local lastEquipped: string? = nil
local nameToken = 0

local function shortName(id: string): string
	local name = GameData.displayName(id)
	-- The first word is enough under a small icon ("Picareta").
	local first = string.match(name, "^[^%s(]+") or name
	return first
end

local function showName(text: string)
	local label = nameLabel
	if not label then
		return
	end
	nameToken += 1
	local token = nameToken
	label.Text = text
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.4
	label.Visible = text ~= ""
	task.delay(NAME_SECONDS, function()
		if token ~= nameToken then
			return
		end
		local info = TweenInfo.new(0.4)
		TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
			:Play()
	end)
end

-- Things you use with F (UseItem); tools with a mining tier mine with Q.
local USABLE: { [string]: boolean } = {
	fruta = true,
	bandagem = true,
	muda = true,
	balde = true,
	lanterna = true,
	scanner = true,
}

-- A short "which key" hint shown with the name of the item in the hand.
local function hintFor(itemId: string): string
	local keyboard = UserInputService.KeyboardEnabled
	if GameData.miningTier(itemId) > 0 then
		return if keyboard then "  ·  segure Q para minerar" else "  ·  segure Minerar"
	end
	local item = GameData.items[itemId]
	if USABLE[itemId] or (item and (item.category == "arma" or item.category == "traje")) then
		return if keyboard then "  ·  aperte F para usar" else "  ·  toque em Usar"
	end
	return ""
end

local function refresh()
	local showKeys = UserInputService.KeyboardEnabled
	for index, slot in slots do
		local id = InventoryState.hotbar[index] or ""
		local count = if id ~= "" then InventoryState.count(id) else 0
		Icons.set(slot.icon, id)
		if id ~= "" and count == 0 then
			-- Assigned but used up: shown faded until you get more.
			slot.icon.BackgroundTransparency = 0.65
		end
		slot.count.Text = if count > 1 then `{count}` elseif id ~= "" and count == 0 then "0" else ""
		slot.name.Text = if id ~= "" then shortName(id) else ""
		slot.key.Visible = showKeys
		local selected = index == InventoryState.selected
		slot.stroke.Color = if selected then Theme.Colors.Accent else Theme.Colors.Outline
		slot.stroke.Thickness = if selected then 4 else 2
		slot.stroke.Transparency = if selected then 0 else 0.5
		slot.button.BackgroundColor3 = if selected
			then Theme.Colors.PanelLight
			else Theme.Colors.Panel
	end

	local equipped = InventoryState.getEquipped()
	if equipped ~= lastEquipped then
		lastEquipped = equipped
		showName(
			if equipped then GameData.displayName(equipped) .. hintFor(equipped) else "Mãos livres"
		)
	end
end

local function reposition()
	local screen = gui
	local frame = bar
	if not screen or not frame then
		return
	end
	local width = frame.AbsoluteSize.X / Layout.scale()
	if width <= 0 then
		width = SLOT_SIZE * 5 + SLOT_GAP * 4 + PADDING * 2
	end
	local centerX = Layout.bottomCenterX(screen, width)
	frame.Position = UDim2.new(0, centerX, 1, -Layout.MARGIN)
	local label = nameLabel
	if label then
		label.Position = UDim2.new(0, centerX, 1, -(Layout.MARGIN + SLOT_SIZE + PADDING * 2 + 4))
	end
end

local function makeSlot(index: number, parent: Instance): Slot
	local button = Instance.new("TextButton")
	button.Name = `Slot{index}`
	button.LayoutOrder = index
	button.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	button.BackgroundColor3 = Theme.Colors.Panel
	button.BackgroundTransparency = 0.15
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Text = ""
	button.Selectable = false
	button.Parent = parent
	Theme.corner(button, UDim.new(0, 12))
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.Colors.Outline
	stroke.Thickness = 2
	stroke.Transparency = 0.5
	stroke.Parent = button

	local icon = Icons.make("", UDim2.fromScale(0.62, 0.62), button)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.fromScale(0.5, 0.07)

	local name = Theme.label("Name", "", UDim2.fromScale(0.96, 0.26), button)
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Position = UDim2.fromScale(0.5, 0.98)
	name.TextStrokeTransparency = 0.5
	local nameLimit = name:FindFirstChildOfClass("UITextSizeConstraint")
	if nameLimit then
		nameLimit.MaxTextSize = 13
		nameLimit.MinTextSize = 7
	end

	local count = Theme.label("Count", "", UDim2.fromScale(0.5, 0.3), button)
	count.AnchorPoint = Vector2.new(1, 0)
	count.Position = UDim2.fromScale(0.97, 0.02)
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextStrokeTransparency = 0.2
	count.ZIndex = 3

	local key = Theme.label("Key", `{index}`, UDim2.fromScale(0.3, 0.26), button)
	key.Position = UDim2.fromScale(0.05, 0.03)
	key.TextXAlignment = Enum.TextXAlignment.Left
	key.TextColor3 = Theme.Colors.TextSoft
	key.ZIndex = 3

	button.Activated:Connect(function()
		InventoryState.select(index)
	end)

	return {
		button = button,
		icon = icon,
		count = count,
		name = name,
		key = key,
		stroke = stroke,
	}
end

local function build()
	local screen = Layout.screen("Hotbar", 4)

	local frame = Theme.panel("Bar", UDim2.fromOffset(0, SLOT_SIZE + PADDING * 2), screen)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.BackgroundTransparency = 0.35
	Theme.padding(frame, PADDING)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, SLOT_GAP)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = frame
	for index = 1, InventoryState.HOTBAR_SIZE do
		table.insert(slots, makeSlot(index, frame))
	end

	-- The name of the item in the hand, shown for a moment above the bar.
	local label = Theme.label("EquippedName", "", UDim2.fromOffset(320, 30), screen)
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.TextStrokeTransparency = 0.4
	label.Visible = false
	nameLabel = label

	gui = screen
	bar = frame
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(reposition)
end

local function cycle(step: number)
	local size = InventoryState.HOTBAR_SIZE
	InventoryState.select((InventoryState.selected - 1 + step) % size + 1)
end

function HotbarController.start()
	Layout.start()
	InventoryState.start()
	build()

	for index, action in HOTBAR_ACTIONS do
		ActionInput.onBegan(action, function()
			InventoryState.select(index)
		end)
	end
	ActionInput.onBegan("HotbarPrev", function()
		cycle(-1)
	end)
	ActionInput.onBegan("HotbarNext", function()
		cycle(1)
	end)

	InventoryState.changed:Connect(refresh)
	Layout.changed:Connect(reposition)
	UserInputService.LastInputTypeChanged:Connect(refresh)
	refresh()
	reposition()
end

return HotbarController
