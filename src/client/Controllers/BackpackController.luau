--!strict
-- The Mochila menu (button "Mochila", key B, gamepad Select). Two tabs:
--   Itens      everything you carry, with counts; pick one to read about
--              it and "Pôr na barra" (put it in the selected hotbar slot)
--   Construir  the crafting recipes (Gameplay/CraftingPanel)
-- The "Usar" prompt of a station also opens it, on the Construir tab.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local Gameplay = Client:WaitForChild("Gameplay")
local CraftingPanel = require(Gameplay:WaitForChild("CraftingPanel"))
local Describe = require(Gameplay:WaitForChild("Describe"))
local Icons = require(Gameplay:WaitForChild("Icons"))
local InventoryState = require(Gameplay:WaitForChild("InventoryState"))
local KnowledgeState = require(Gameplay:WaitForChild("KnowledgeState"))
local Layout = require(Gameplay:WaitForChild("Layout"))
local Menus = require(Gameplay:WaitForChild("Menus"))

local MENU = "Mochila"
local MAX_WIDTH = 780
local MAX_HEIGHT = 520
local HEADER = 46
local CELL = Vector2.new(78, 94)
local STATION_REFRESH = 1 -- seconds between "which station is near" checks

type Cell = {
	button: TextButton,
	icon: Frame,
	count: TextLabel,
	name: TextLabel,
}

local BackpackController = {}

local gui: ScreenGui? = nil
local panel: Frame? = nil
local itemsTab: Frame? = nil
local tabButtons: { [string]: TextButton } = {}
local grid: ScrollingFrame? = nil
local emptyLabel: TextLabel? = nil
local cells: { [string]: Cell } = {}
local selectedId: string? = nil
local currentTab = "Itens"
local openToken = 0

-- Detail panel widgets.
local detailIcon: Frame? = nil
local detailName: TextLabel? = nil
local detailInfo: TextLabel? = nil
local hotbarButton: TextButton? = nil
local removeButton: TextButton? = nil

local function applyRect()
	local screen = gui
	local frame = panel
	if not screen or not frame then
		return
	end
	local rect = Layout.panelRect(screen, MAX_WIDTH, MAX_HEIGHT)
	frame.Position = UDim2.fromOffset(rect.x, rect.y)
	frame.Size = UDim2.fromOffset(rect.w, rect.h)
end

-- Everything we carry, items first (in data order), then resources.
local function ownedIds(): { string }
	local ids = {}
	for _, item in GameData.itemList do
		if InventoryState.count(item.id) > 0 then
			table.insert(ids, item.id)
		end
	end
	for _, resource in GameData.resourceList do
		if InventoryState.count(resource.id) > 0 then
			table.insert(ids, resource.id)
		end
	end
	return ids
end

local function refreshDetail()
	local id = selectedId
	local name = detailName
	local info = detailInfo
	local icon = detailIcon
	local put = hotbarButton
	local remove = removeButton
	if not name or not info or not icon or not put or not remove then
		return
	end
	if not id or InventoryState.count(id) <= 0 then
		Icons.set(icon, "")
		name.Text = "Escolha um item"
		info.Text = "Toque em um item para ver o que ele é e colocá-lo na barra."
		put.Visible = false
		remove.Visible = false
		return
	end
	Icons.set(icon, id)
	name.Text = `{GameData.displayName(id)} ×{InventoryState.count(id)}`
	local lines = {}
	local resource = GameData.resources[id]
	local item = GameData.items[id]
	if resource then
		if resource.formula then
			table.insert(lines, `🧪 Fórmula: {resource.formula}`)
		end
		table.insert(lines, resource.description)
		table.insert(lines, `📍 {resource.where} ({Describe.bodies(resource.bodies)})`)
		local discovers = resource.discovers
		if discovers then
			local science = GameData.sciences[discovers]
			if science then
				local known = KnowledgeState.knows(science.id)
				table.insert(
					lines,
					if known then `✨ Ensinou: {science.name}` else `✨ Ensina: {science.name}`
				)
			end
		end
	elseif item then
		table.insert(lines, item.description)
		local stats = Describe.itemStats(id)
		if stats ~= "" then
			table.insert(lines, stats)
		end
	end
	info.Text = table.concat(lines, "\n\n")

	local slot = InventoryState.slotOf(id)
	put.Visible = true
	put.Text = if slot == InventoryState.selected
		then `Na barra (espaço {slot}) ✔`
		else `Pôr na barra (espaço {InventoryState.selected})`
	remove.Visible = slot ~= nil
end

local function selectItem(id: string)
	selectedId = id
	for cellId, cell in cells do
		local stroke = cell.button:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if cellId == id then Theme.Colors.Accent else Theme.Colors.Outline
			stroke.Thickness = if cellId == id then 3 else 2
		end
	end
	refreshDetail()
end

local function makeCell(id: string, parent: Instance): Cell
	local button = Instance.new("TextButton")
	button.Name = id
	button.Text = ""
	button.BackgroundColor3 = Theme.Colors.PanelLight
	button.BackgroundTransparency = 0.3
	button.AutoButtonColor = true
	button.BorderSizePixel = 0
	Theme.corner(button, UDim.new(0, 12))
	Theme.stroke(button, 2, 0.5)

	local icon = Icons.make(id, UDim2.fromScale(0.7, 0.58), button)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.fromScale(0.5, 0.06)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = icon

	local count = Theme.label("Count", "", UDim2.fromScale(0.6, 0.24), button)
	count.AnchorPoint = Vector2.new(1, 0)
	count.Position = UDim2.fromScale(0.97, 0.02)
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextStrokeTransparency = 0.2
	count.ZIndex = 3

	local name = Theme.label("Name", GameData.displayName(id), UDim2.fromScale(0.96, 0.3), button)
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Position = UDim2.fromScale(0.5, 0.98)
	local limit = name:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MaxTextSize = 13
		limit.MinTextSize = 7
	end

	button.Activated:Connect(function()
		selectItem(id)
	end)
	button.Parent = parent
	return { button = button, icon = icon, count = count, name = name }
end

local function refreshItems()
	local scroller = grid
	if not scroller then
		return
	end
	local ids = ownedIds()
	local shown: { [string]: boolean } = {}
	for order, id in ids do
		local cell = cells[id]
		if not cell then
			cell = makeCell(id, scroller)
			cells[id] = cell
		end
		cell.button.LayoutOrder = order
		cell.button.Visible = true
		cell.count.Text = `{InventoryState.count(id)}`
		shown[id] = true
	end
	for id, cell in cells do
		if not shown[id] then
			cell.button.Visible = false
		end
	end
	local empty = emptyLabel
	if empty then
		empty.Visible = #ids == 0
	end
	local current = selectedId
	if not current or not shown[current] then
		local first = ids[1]
		selectedId = first
		if first then
			selectItem(first)
			return
		end
	end
	refreshDetail()
end

local function showTab(name: string)
	currentTab = name
	local items = itemsTab
	if items then
		items.Visible = name == "Itens"
	end
	CraftingPanel.setVisible(name == "Construir")
	for tabName, button in tabButtons do
		button.BackgroundColor3 = if tabName == name
			then Theme.Colors.Accent
			else Theme.Colors.PanelLight
	end
	if name == "Itens" then
		refreshItems()
	end
end

local function hide()
	local frame = panel
	if frame then
		frame.Visible = false
	end
end

local function open(tab: string, station: string?)
	local frame = panel
	if not frame then
		return
	end
	applyRect()
	frame.Visible = true
	showTab(tab)
	if tab == "Construir" then
		CraftingPanel.pickStation(station)
	end
	local first: GuiObject? = if tab == "Construir"
		then CraftingPanel.firstSelectable()
		else tabButtons[tab]
	Menus.open(MENU, first)

	-- While open, notice when we walk up to a station (one loop at a time).
	openToken += 1
	local token = openToken
	task.spawn(function()
		while Menus.isOpen(MENU) and token == openToken do
			task.wait(STATION_REFRESH)
			if Menus.isOpen(MENU) and token == openToken and currentTab == "Construir" then
				CraftingPanel.refresh()
			end
		end
	end)
end

local function close()
	Menus.close(MENU)
end

local function build()
	local screen = Layout.screen("Mochila", 6)
	local frame = Theme.panel("Panel", UDim2.fromOffset(MAX_WIDTH, MAX_HEIGHT), screen)
	frame.Visible = false
	Theme.padding(frame, 10)
	panel = frame
	gui = screen

	-- Header: title, tabs and the close button.
	local title = Theme.label("Title", "🎒 Mochila", UDim2.new(0.3, 0, 0, HEADER - 8), frame)
	title.TextXAlignment = Enum.TextXAlignment.Left
	for index, tabName in { "Itens", "Construir" } do
		local button =
			Theme.button(`Tab_{tabName}`, tabName, UDim2.new(0.22, -6, 0, HEADER - 8), frame)
		button.Position = UDim2.new(0.3 + (index - 1) * 0.22, 0, 0, 0)
		button.Activated:Connect(function()
			showTab(tabName)
			if tabName == "Construir" then
				CraftingPanel.pickStation(nil)
			end
		end)
		tabButtons[tabName] = button
	end
	local closeButton =
		Theme.button("Close", "✕", UDim2.fromOffset(HEADER - 8, HEADER - 8), frame)
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.fromScale(1, 0)
	closeButton.BackgroundColor3 = Theme.Colors.Bad
	closeButton.Activated:Connect(close)

	-- Items tab: a grid on the left, the details on the right.
	local items = Instance.new("Frame")
	items.Name = "Items"
	items.BackgroundTransparency = 1
	items.Position = UDim2.fromOffset(0, HEADER)
	items.Size = UDim2.new(1, 0, 1, -HEADER)
	items.Parent = frame
	itemsTab = items

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "Grid"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Size = UDim2.new(0.58, -6, 1, 0)
	scroller.CanvasSize = UDim2.new()
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.ScrollBarThickness = 8
	scroller.ScrollingDirection = Enum.ScrollingDirection.Y
	scroller.Selectable = false
	scroller.Parent = items
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(CELL.X, CELL.Y)
	gridLayout.CellPadding = UDim2.fromOffset(6, 6)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = scroller
	grid = scroller

	local empty = Theme.label(
		"Empty",
		"A mochila está vazia. Pegue galhos e pedrinhas no chão! 🌿",
		UDim2.new(0.58, -12, 0, 60),
		items
	)
	empty.TextColor3 = Theme.Colors.TextSoft
	empty.Visible = false
	emptyLabel = empty

	local detail = Theme.panel("Detail", UDim2.new(0.42, 0, 1, 0), items)
	detail.AnchorPoint = Vector2.new(1, 0)
	detail.Position = UDim2.fromScale(1, 0)
	detail.BackgroundColor3 = Theme.Colors.PanelLight
	detail.BackgroundTransparency = 0.35
	Theme.padding(detail, 8)

	local icon = Icons.make("", UDim2.fromOffset(64, 64), detail)
	detailIcon = icon
	local name = Theme.label("Name", "", UDim2.new(1, -72, 0, 56), detail)
	name.Position = UDim2.fromOffset(72, 4)
	name.TextXAlignment = Enum.TextXAlignment.Left
	detailName = name

	local infoScroller = Instance.new("ScrollingFrame")
	infoScroller.Name = "Info"
	infoScroller.BackgroundTransparency = 1
	infoScroller.BorderSizePixel = 0
	infoScroller.Position = UDim2.fromOffset(0, 72)
	infoScroller.Size = UDim2.new(1, 0, 1, -72 - 96)
	infoScroller.CanvasSize = UDim2.new()
	infoScroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	infoScroller.ScrollBarThickness = 6
	infoScroller.Selectable = false
	infoScroller.Parent = detail
	local info = Instance.new("TextLabel")
	info.Name = "Text"
	info.BackgroundTransparency = 1
	info.Size = UDim2.new(1, -8, 0, 0)
	info.AutomaticSize = Enum.AutomaticSize.Y
	info.Font = Theme.BodyFont
	info.TextSize = 16
	info.TextWrapped = true
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.TextColor3 = Theme.Colors.Text
	info.Text = ""
	info.Parent = infoScroller
	detailInfo = info

	local put = Theme.button("PutInHotbar", "Pôr na barra", UDim2.new(1, 0, 0, 44), detail)
	put.AnchorPoint = Vector2.new(0, 1)
	put.Position = UDim2.new(0, 0, 1, -48)
	put.BackgroundColor3 = Theme.Colors.Good
	put.Activated:Connect(function()
		local id = selectedId
		if id then
			InventoryState.setSlot(InventoryState.selected, id)
		end
	end)
	hotbarButton = put

	local remove =
		Theme.button("RemoveFromHotbar", "Tirar da barra", UDim2.new(1, 0, 0, 40), detail)
	remove.AnchorPoint = Vector2.new(0, 1)
	remove.Position = UDim2.fromScale(0, 1)
	remove.BackgroundColor3 = Theme.Colors.PanelLight
	remove.Activated:Connect(function()
		local id = selectedId
		local slot = if id then InventoryState.slotOf(id) else nil
		if slot then
			InventoryState.setSlot(slot, "")
		end
	end)
	removeButton = remove

	-- Construir tab.
	local craft = Instance.new("Frame")
	craft.Name = "Craft"
	craft.BackgroundTransparency = 1
	craft.Position = UDim2.fromOffset(0, HEADER)
	craft.Size = UDim2.new(1, 0, 1, -HEADER)
	craft.Parent = frame
	CraftingPanel.build(craft)
	CraftingPanel.setVisible(false)

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function BackpackController.start()
	Layout.start()
	Menus.start()
	InventoryState.start()
	KnowledgeState.start()
	build()
	Menus.register(MENU, hide)

	ActionInput.onBegan("Inventory", function()
		if Menus.isOpen(MENU) then
			close()
		else
			open("Itens", nil)
		end
	end)

	Net.event("Crafting.Open").OnClientEvent:Connect(function(stationId: unknown)
		open("Construir", if typeof(stationId) == "string" then stationId else nil)
	end)

	InventoryState.changed:Connect(function()
		if Menus.isOpen(MENU) and currentTab == "Itens" then
			refreshItems()
		end
	end)
	KnowledgeState.changed:Connect(function()
		if Menus.isOpen(MENU) and currentTab == "Itens" then
			refreshDetail()
		end
	end)
	Layout.changed:Connect(applyRect)
end

return BackpackController
