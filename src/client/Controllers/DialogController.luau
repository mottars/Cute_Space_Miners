--!strict
-- The conversation panel at the bottom of the screen. The server sends
-- "Dialog.Show" with an NPC's lines and choices; the text types itself
-- letter by letter (tap, click, Space, Enter or A to skip or go on), then up
-- to three choices and "Tchau!" appear. Choices go back on "Dialog.Choose"
-- (token, number; 0 = goodbye) and the server answers with the next lines
-- or "Dialog.Close". Gameplay input and other prompts pause meanwhile.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))

local BLOCK_REASON = "dialogo"
local LETTERS_PER_SECOND = 45
local MAX_CHOICES = 3
local MAX_LINE_LENGTH = 300

type Payload = {
	name: string,
	role: string,
	color: Color3,
	lines: { string },
	choices: { string },
	token: number,
}

local DialogController = {}

local chooseRemote: RemoteEvent
local panel: Frame
local nameLabel: TextLabel
local roleLabel: TextLabel
local namePill: Frame
local textLabel: TextLabel
local nextButton: TextButton
local choiceButtons: { TextButton } = {}
local byeButton: TextButton

local current: Payload? = nil
local lineIndex = 1
local typing = false
local typeStart = 0
local letters = 0
local waiting = false

local function text(value: unknown, fallback: string): string
	if typeof(value) == "string" then
		return string.sub(value, 1, MAX_LINE_LENGTH)
	end
	return fallback
end

-- Checks what the server sent (defensive: never trust shapes blindly).
local function parse(value: unknown): Payload?
	if typeof(value) ~= "table" then
		return nil
	end
	local data = (value :: any) :: { [string]: unknown }
	local token = data.token
	local rawLines = data.lines
	if typeof(token) ~= "number" or typeof(rawLines) ~= "table" then
		return nil
	end
	local lines: { string } = {}
	for _, line in (rawLines :: any) :: { unknown } do
		if typeof(line) == "string" then
			table.insert(lines, string.sub(line, 1, MAX_LINE_LENGTH))
		end
	end
	if #lines == 0 then
		return nil
	end
	local choices: { string } = {}
	local rawChoices = data.choices
	if typeof(rawChoices) == "table" then
		for _, choice in (rawChoices :: any) :: { unknown } do
			if typeof(choice) == "string" and #choices < MAX_CHOICES then
				table.insert(choices, string.sub(choice, 1, 60))
			end
		end
	end
	local color = data.color
	return {
		name = text(data.name, "?"),
		role = text(data.role, ""),
		color = if typeof(color) == "Color3" then color else Theme.Colors.Accent,
		lines = lines,
		choices = choices,
		token = token,
	}
end

local function usingGamepad(): boolean
	local last = UserInputService:GetLastInputType()
	return last.Name:sub(1, 7) == "Gamepad"
end

local function setButtons()
	local payload = current
	local lastLine = payload ~= nil and lineIndex >= #payload.lines
	local showChoices = payload ~= nil and lastLine and not typing and #payload.choices > 0
	for index, button in choiceButtons do
		local label = if payload and showChoices then payload.choices[index] else nil
		button.Visible = label ~= nil
		button.Text = label or ""
		button.AutoButtonColor = not waiting
		button.BackgroundTransparency = if waiting then 0.5 else 0
	end
	byeButton.Visible = showChoices
	nextButton.Visible = payload ~= nil and not showChoices
	nextButton.Text = if lastLine
			and payload
			and #payload.choices == 0
		then "Tchau!"
		else "Próximo"
	if usingGamepad() and payload then
		GuiService.SelectedObject = if showChoices then choiceButtons[1] else nextButton
	end
end

local function showLine()
	local payload = current
	if not payload then
		return
	end
	local line = payload.lines[lineIndex] or ""
	textLabel.Text = line
	letters = utf8.len(line) or #line
	textLabel.MaxVisibleGraphemes = 0
	typing = true
	typeStart = os.clock()
	setButtons()
end

local function finishTyping()
	typing = false
	textLabel.MaxVisibleGraphemes = -1
	setButtons()
end

local function closePanel()
	if not current and not panel.Visible then
		return
	end
	current = nil
	typing = false
	waiting = false
	panel.Visible = false
	GuiService.SelectedObject = nil
	ActionInput.unblock(BLOCK_REASON)
	ProximityPromptService.Enabled = true
end

local function goodbye()
	local payload = current
	if payload then
		chooseRemote:FireServer(payload.token, 0)
	end
	closePanel()
end

local function choose(index: number)
	local payload = current
	if
		not payload
		or waiting
		or typing
		or lineIndex < #payload.lines
		or not payload.choices[index]
	then
		return
	end
	waiting = true
	setButtons()
	chooseRemote:FireServer(payload.token, index)
end

local function advance()
	local payload = current
	if not payload or waiting then
		return
	end
	if typing then
		finishTyping()
	elseif lineIndex < #payload.lines then
		lineIndex += 1
		showLine()
	elseif #payload.choices == 0 then
		goodbye()
	end
end

local function onShow(value: unknown)
	local payload = parse(value)
	if not payload then
		return
	end
	current = payload
	waiting = false
	lineIndex = 1
	nameLabel.Text = payload.name
	roleLabel.Text = payload.role
	namePill.BackgroundColor3 = payload.color
	if not panel.Visible then
		panel.Visible = true
		ActionInput.block(BLOCK_REASON)
		ProximityPromptService.Enabled = false
	end
	showLine()
end

local function build()
	local gui = Theme.screen("Dialog", 6)

	panel = Theme.panel("DialogPanel", UDim2.new(1, -32, 0, 220), gui)
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -16)
	panel.Visible = false
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(700, 240)
	limit.Parent = panel

	namePill = Theme.panel("NamePill", UDim2.fromOffset(230, 40), panel)
	namePill.Position = UDim2.fromOffset(14, -22)
	namePill.BackgroundColor3 = Theme.Colors.Accent
	nameLabel = Theme.label("Name", "", UDim2.new(1, -16, 0.62, 0), namePill)
	nameLabel.Position = UDim2.fromOffset(8, 2)
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	roleLabel = Theme.label("Role", "", UDim2.new(1, -16, 0.34, 0), namePill)
	roleLabel.Position = UDim2.new(0, 8, 0.62, 0)
	roleLabel.TextXAlignment = Enum.TextXAlignment.Left
	roleLabel.TextColor3 = Theme.Colors.TextSoft

	-- Tapping the text skips the typing or goes on (and frees the mouse).
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.BackgroundTransparency = 1
	skip.Text = ""
	skip.Modal = true
	skip.Selectable = false
	skip.Position = UDim2.fromOffset(12, 24)
	skip.Size = UDim2.new(1, -24, 1, -122)
	skip.Parent = panel
	skip.Activated:Connect(advance)

	textLabel = Theme.label("Text", "", UDim2.new(1, -36, 1, -128), panel)
	textLabel.Position = UDim2.fromOffset(18, 28)
	textLabel.Font = Enum.Font.GothamMedium
	textLabel.TextWrapped = true
	textLabel.TextScaled = true
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	textLabel.TextYAlignment = Enum.TextYAlignment.Top
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 22
	textLimit.MinTextSize = 12
	textLimit.Parent = textLabel

	local grid = Instance.new("Frame")
	grid.Name = "Choices"
	grid.BackgroundTransparency = 1
	grid.AnchorPoint = Vector2.new(0, 1)
	grid.Position = UDim2.new(0, 12, 1, -10)
	grid.Size = UDim2.new(1, -24, 0, 88)
	grid.Parent = panel
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.5, -4, 0, 40)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	for index = 1, MAX_CHOICES do
		local button = Theme.button(`Choice{index}`, "", UDim2.fromScale(1, 1), grid)
		button.LayoutOrder = index
		button.Visible = false
		button.Activated:Connect(function()
			choose(index)
		end)
		table.insert(choiceButtons, button)
	end
	byeButton = Theme.button("Bye", "Tchau!", UDim2.fromScale(1, 1), grid)
	byeButton.LayoutOrder = MAX_CHOICES + 1
	byeButton.BackgroundColor3 = Theme.Colors.PanelLight
	byeButton.Visible = false
	byeButton.Activated:Connect(goodbye)

	nextButton = Theme.button("Next", "Próximo", UDim2.fromOffset(150, 40), panel)
	nextButton.AnchorPoint = Vector2.new(1, 1)
	nextButton.Position = UDim2.new(1, -12, 1, -10)
	nextButton.Activated:Connect(advance)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function DialogController.init() end

function DialogController.start()
	chooseRemote = Net.event("Dialog.Choose")
	build()
	Net.event("Dialog.Show").OnClientEvent:Connect(onShow)
	Net.event("Dialog.Close").OnClientEvent:Connect(closePanel)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not current then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.ButtonB or key == Enum.KeyCode.Escape then
			goodbye()
		elseif processed then
			return
		elseif
			key == Enum.KeyCode.Space
			or key == Enum.KeyCode.Return
			or key == Enum.KeyCode.ButtonA
		then
			advance()
		elseif key == Enum.KeyCode.One or key == Enum.KeyCode.Two or key == Enum.KeyCode.Three then
			choose(key.Value - Enum.KeyCode.Zero.Value)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if typing then
			local shown = math.floor((os.clock() - typeStart) * LETTERS_PER_SECOND)
			if shown >= letters then
				finishTyping()
			else
				textLabel.MaxVisibleGraphemes = shown
			end
		end
	end)
end

return DialogController
