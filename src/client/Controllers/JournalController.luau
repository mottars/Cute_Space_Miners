--!strict
-- The Ciências journal (button "Ciências", key J, gamepad D-pad up): every
-- science grouped by field. Known ones are bright with their description;
-- unknown ones are dim and say how to learn them (which book and where,
-- which mineral to find, what to research, which feat). Research sciences
-- get a "Pesquisar" button that works next to a laboratory.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local Gameplay = Client:WaitForChild("Gameplay")
local Describe = require(Gameplay:WaitForChild("Describe"))
local InventoryState = require(Gameplay:WaitForChild("InventoryState"))
local KnowledgeState = require(Gameplay:WaitForChild("KnowledgeState"))
local Layout = require(Gameplay:WaitForChild("Layout"))
local Menus = require(Gameplay:WaitForChild("Menus"))

local MENU = "Ciencias"
local MAX_WIDTH = 780
local MAX_HEIGHT = 540
local HEADER = 46
local ALL = "Todas"
local LAB_REFRESH = 1

local FIELD_ICONS: { [string]: string } = {
	Geologia = "⛰️",
	Biologia = "🌿",
	["Química"] = "⚗️",
	Engenharia = "🔧",
	["Física"] = "⚛️",
	Astronomia = "🔭",
	["Exótica"] = "👾",
}

type Card = {
	frame: Frame,
	title: TextLabel,
	body: TextLabel,
	button: TextButton,
}

local JournalController = {}

local gui: ScreenGui? = nil
local panel: Frame? = nil
local titleLabel: TextLabel? = nil
local list: ScrollingFrame? = nil
local filterButtons: { [string]: TextButton } = {}
local cards: { [string]: Card } = {}
local field = ALL
local labNear = false
local openToken = 0

local function fields(): { string }
	local found = {}
	for _, science in GameData.scienceList do
		if not table.find(found, science.field) then
			table.insert(found, science.field)
		end
	end
	return found
end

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

local function canResearch(science: GameData.Science): boolean
	local cost = science.learn.cost or {}
	for id, need in cost do
		if InventoryState.count(id) < need then
			return false
		end
	end
	return labNear and KnowledgeState.requiresMet(science)
end

local function makeCard(science: GameData.Science, parent: Instance): Card
	local frame = Theme.panel(`Science_{science.id}`, UDim2.new(1, -10, 0, 0), parent)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Theme.Colors.PanelLight
	Theme.padding(frame, 8)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = frame

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 1
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 24)
	title.Font = Theme.Font
	title.TextSize = 20
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Theme.Colors.Text
	title.RichText = true
	title.Parent = frame

	local body = Instance.new("TextLabel")
	body.Name = "Body"
	body.LayoutOrder = 2
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.Font = Theme.BodyFont
	body.TextSize = 16
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextColor3 = Theme.Colors.TextSoft
	body.Parent = frame

	local button = Theme.button("Research", "🔬 Pesquisar", UDim2.fromOffset(170, 40), frame)
	button.LayoutOrder = 3
	button.Visible = false
	button.Activated:Connect(function()
		if button.Active then
			KnowledgeState.research(science.id)
		end
	end)

	return { frame = frame, title = title, body = body, button = button }
end

local function refresh()
	local scroller = list
	if not scroller then
		return
	end
	local title = titleLabel
	if title then
		title.Text = `📘 Ciências {KnowledgeState.countKnown()}/{#GameData.scienceList}`
	end
	for name, button in filterButtons do
		button.BackgroundColor3 = if name == field
			then Theme.Colors.Accent
			else Theme.Colors.PanelLight
	end

	local sciences = {}
	for _, science in GameData.scienceList do
		if field == ALL or science.field == field then
			table.insert(sciences, science)
		end
	end
	table.sort(sciences, function(a, b)
		if a.tier ~= b.tier then
			return a.tier < b.tier
		end
		return a.name < b.name
	end)

	for _, card in cards do
		card.frame.Visible = false
	end
	for order, science in sciences do
		local card = cards[science.id]
		if not card then
			card = makeCard(science, scroller)
			cards[science.id] = card
		end
		card.frame.LayoutOrder = order
		card.frame.Visible = true
		local known = KnowledgeState.knows(science.id)
		local icon = FIELD_ICONS[science.field] or "✨"
		local status = if known then "✅" else "❔"
		card.title.Text =
			`{status} {science.name}  <font size="14" color="#D7CDF5">{icon} {science.field} · nível {science.tier}</font>`
		card.title.TextTransparency = if known then 0 else 0.25
		card.body.Text = if known then science.description else Describe.howToLearn(science)
		card.body.TextColor3 = if known then Theme.Colors.Text else Theme.Colors.TextSoft
		card.frame.BackgroundTransparency = if known then 0.15 else 0.55

		local research = science.learn.type == "research" and not known
		card.button.Visible = research
		if research then
			local ready = canResearch(science)
			card.button.Active = ready
			card.button.AutoButtonColor = ready
			card.button.BackgroundColor3 = if ready then Theme.Colors.Good else Theme.Colors.Locked
			card.button.Text = if not labNear
				then "🔬 Vá até um Laboratório"
				elseif not KnowledgeState.requiresMet(science) then "🔒 Pesquisar"
				elseif ready then "🔬 Pesquisar"
				else "🔬 Faltam materiais"
		end
	end
end

local function updateLab(): boolean
	local root = CharacterState.root
	local near = if root then Describe.stationsNear(root.Position).laboratorio == true else false
	local changed = near ~= labNear
	labNear = near
	return changed
end

local function hide()
	local frame = panel
	if frame then
		frame.Visible = false
	end
end

local function open()
	local frame = panel
	if not frame then
		return
	end
	applyRect()
	updateLab()
	frame.Visible = true
	refresh()
	Menus.open(MENU, filterButtons[field])
	openToken += 1
	local token = openToken
	task.spawn(function()
		while Menus.isOpen(MENU) and token == openToken do
			task.wait(LAB_REFRESH)
			if Menus.isOpen(MENU) and token == openToken and updateLab() then
				refresh()
			end
		end
	end)
end

local function build()
	local screen = Layout.screen("Ciencias", 6)
	local frame = Theme.panel("Panel", UDim2.fromOffset(MAX_WIDTH, MAX_HEIGHT), screen)
	frame.Visible = false
	Theme.padding(frame, 10)
	panel = frame
	gui = screen

	local title =
		Theme.label("Title", "📘 Ciências", UDim2.new(1, -HEADER, 0, HEADER - 8), frame)
	title.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel = title
	local closeButton =
		Theme.button("Close", "✕", UDim2.fromOffset(HEADER - 8, HEADER - 8), frame)
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.fromScale(1, 0)
	closeButton.BackgroundColor3 = Theme.Colors.Bad
	closeButton.Activated:Connect(function()
		Menus.close(MENU)
	end)

	-- Field filters on the left.
	local filters = Instance.new("ScrollingFrame")
	filters.Name = "Fields"
	filters.BackgroundTransparency = 1
	filters.BorderSizePixel = 0
	filters.Position = UDim2.fromOffset(0, HEADER)
	filters.Size = UDim2.new(0.28, -6, 1, -HEADER)
	filters.CanvasSize = UDim2.new()
	filters.AutomaticCanvasSize = Enum.AutomaticSize.Y
	filters.ScrollBarThickness = 6
	filters.Selectable = false
	filters.Parent = frame
	local filterLayout = Instance.new("UIListLayout")
	filterLayout.SortOrder = Enum.SortOrder.LayoutOrder
	filterLayout.Padding = UDim.new(0, 6)
	filterLayout.Parent = filters
	local names = { ALL }
	for _, name in fields() do
		table.insert(names, name)
	end
	for index, name in names do
		local label = if name == ALL then "✨ Todas" else `{FIELD_ICONS[name] or "✨"} {name}`
		local button = Theme.button(`Field_{name}`, label, UDim2.new(1, -8, 0, 42), filters)
		button.LayoutOrder = index
		button.Activated:Connect(function()
			field = name
			local scroller = list
			if scroller then
				scroller.CanvasPosition = Vector2.zero
			end
			refresh()
		end)
		filterButtons[name] = button
	end

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "Sciences"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.AnchorPoint = Vector2.new(1, 0)
	scroller.Position = UDim2.new(1, 0, 0, HEADER)
	scroller.Size = UDim2.new(0.72, 0, 1, -HEADER)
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

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function JournalController.start()
	Layout.start()
	Menus.start()
	InventoryState.start()
	KnowledgeState.start()
	build()
	Menus.register(MENU, hide)

	ActionInput.onBegan("Journal", function()
		if Menus.isOpen(MENU) then
			Menus.close(MENU)
		else
			open()
		end
	end)
	KnowledgeState.changed:Connect(function()
		if Menus.isOpen(MENU) then
			refresh()
		end
	end)
	InventoryState.changed:Connect(function()
		if Menus.isOpen(MENU) then
			refresh()
		end
	end)
	Layout.changed:Connect(applyRect)
end

return JournalController
