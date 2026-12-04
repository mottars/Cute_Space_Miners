--!strict
-- Studio only: the "Modo Adm" panel, a shortcut to the dev commands for
-- testing. Travel to any world, call a test rocket, get tools, learn every
-- science and move the story along. Each button sends a chat command to the
-- server's DevSystem, so it does nothing in a live game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))

local Client = script.Parent.Parent
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local Gameplay = Client:WaitForChild("Gameplay")
local Layout = require(Gameplay:WaitForChild("Layout"))
local Menus = require(Gameplay:WaitForChild("Menus"))

local AdminController = {}

local MENU = "Adm"
local MAX_WIDTH = 620
local MAX_HEIGHT = 460
local HEADER = 44

local gui: ScreenGui? = nil
local panel: Frame? = nil

type Shortcut = { text: string, command: string, color: Color3? }

local TOOLS: { Shortcut } = {
	{ text = "🛡️ Modo deus", command = "/deus" },
	{ text = "🗝️ Abrir salas", command = "/chaves" },
	{ text = "⛏️ Picareta de pedra", command = "/dar picareta_pedra 1" },
	{ text = "🪵 20 madeira", command = "/dar madeira 20" },
	{ text = "🪨 20 pedra", command = "/dar pedra 20" },
	{ text = "🌿 20 galhos", command = "/dar galho 20" },
	{ text = "🧠 Aprender tudo", command = "/aprender tudo" },
	{ text = "🤖 Robô chega", command = "/historia chegada" },
	{ text = "💥 Robô derrotado", command = "/historia derrotado" },
	{ text = "🌤️ História calma", command = "/historia calma" },
	{ text = "🛸 Criar drone", command = "/drone" },
	{ text = "📋 Ver comandos", command = "/ajuda" },
}

local function section(title: string, order: number, parent: Instance): Frame
	local label = Theme.label("Title" .. order, title, UDim2.new(1, -8, 0, 26), parent)
	label.LayoutOrder = order
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Theme.Colors.Warning
	local grid = Instance.new("Frame")
	grid.Name = "Grid" .. order
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, -8, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.LayoutOrder = order + 1
	grid.Parent = parent
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(136, 36)
	layout.CellPadding = UDim2.fromOffset(6, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	return grid
end

local function shortcut(item: Shortcut, order: number, parent: Instance, remote: RemoteEvent)
	local button = Theme.button("Button", item.text, UDim2.fromOffset(136, 36), parent)
	button.LayoutOrder = order
	button.BackgroundColor3 = item.color or Theme.Colors.PanelLight
	button.Activated:Connect(function()
		remote:FireServer(item.command)
	end)
end

local function applyRect()
	local screen, frame = gui, panel
	if not screen or not frame then
		return
	end
	local rect = Layout.panelRect(screen, MAX_WIDTH, MAX_HEIGHT)
	frame.Position = UDim2.fromOffset(rect.x, rect.y)
	frame.Size = UDim2.fromOffset(rect.w, rect.h)
end

local function hide()
	local frame = panel
	if frame then
		frame.Visible = false
	end
end

local function build(remote: RemoteEvent)
	local screen = Layout.screen("ModoAdm", 7)
	gui = screen

	local toggle = Theme.button("AdmButton", "🛠️ Adm", UDim2.fromOffset(84, 36), screen)
	toggle.AnchorPoint = Vector2.new(0, 0.5)
	toggle.Position = UDim2.new(0, 8, 0.5, 0)
	toggle.BackgroundColor3 = Theme.Colors.Warning
	toggle.TextColor3 = Theme.Colors.Panel

	local frame = Theme.panel("Panel", UDim2.fromOffset(MAX_WIDTH, MAX_HEIGHT), screen)
	frame.Visible = false
	Theme.padding(frame, 10)
	panel = frame

	local title = Theme.label(
		"Title",
		"🛠️ Modo Adm (só no Studio)",
		UDim2.new(1, -HEADER, 0, HEADER - 8),
		frame
	)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local closeButton =
		Theme.button("Close", "✕", UDim2.fromOffset(HEADER - 8, HEADER - 8), frame)
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.fromScale(1, 0)
	closeButton.BackgroundColor3 = Theme.Colors.Bad
	closeButton.Activated:Connect(function()
		Menus.close(MENU)
	end)

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, HEADER)
	list.Size = UDim2.new(1, 0, 1, -HEADER)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = list

	local travel = section("Ir para (teletransporte)", 1, list)
	local rocket = section("🚀 Foguete de teste (chegue perto e segure E)", 3, list)
	for index, body in GameData.bodyList do
		shortcut({ text = body.name, command = `/ir {body.id}` }, index, travel, remote)
		if body.id ~= "earth" then
			shortcut({
				text = `🚀 {body.name}`,
				command = `/foguete {body.id}`,
				color = Theme.Colors.AccentBlue,
			}, index, rocket, remote)
		end
	end
	local tools = section("Itens e história", 5, list)
	for index, item in TOOLS do
		shortcut(item, index, tools, remote)
	end

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	toggle.Activated:Connect(function()
		if Menus.isOpen(MENU) then
			Menus.close(MENU)
		else
			applyRect()
			frame.Visible = true
			Menus.open(MENU)
		end
	end)
end

function AdminController.start()
	if not RunService:IsStudio() then
		return
	end
	Layout.start()
	Menus.start()
	build(Net.event("Dev.Command"))
	Menus.register(MENU, hide)
	Layout.changed:Connect(applyRect)
end

return AdminController
