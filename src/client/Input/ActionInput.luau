--!strict
-- One place that turns keyboard, mouse, gamepad and touch input into game
-- actions. Systems listen for actions instead of keys, so every action works
-- the same on PC, console and phone.
--
--   local ActionInput = require(Client.Input.ActionInput)
--   ActionInput.onBegan("Mine", function() ... end)
--   ActionInput.onEnded("Mine", function() ... end)
--   if ActionInput.isDown("Mine") then ... end
--
-- Bindings (see the controls table in the design doc):
--   Jump       Space        | A          | Pular button
--   Dash       Shift        | B          | Dash button
--   Attack     Left click   | R2         | Atacar button
--   Mine       Q            | R1         | Minerar button
--   UseItem    F            | L1         | Usar button
--   Inventory  B            | Select     | Mochila button
--   Journal    J            | D-pad up   | Ciências button
--   Map        M            | D-pad down | Mapa button
--   Hotbar1-5  1..5         |            | (tap the hotbar)
--   HotbarPrev / HotbarNext | D-pad left / right
-- Picking things up and talking use ProximityPrompts (E | X | tap).
--
-- While a menu is open, call ActionInput.block("menu name") so gameplay
-- actions stop firing, and ActionInput.unblock("menu name") when it closes.
-- Inventory and Journal still fire, so the same button closes the menu.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Signal = require(
	game:GetService("ReplicatedStorage")
		:WaitForChild("Shared")
		:WaitForChild("Util")
		:WaitForChild("Signal")
)

export type Action =
	"Jump"
	| "Dash"
	| "Attack"
	| "Mine"
	| "UseItem"
	| "Inventory"
	| "Journal"
	| "Map"
	| "Hotbar1"
	| "Hotbar2"
	| "Hotbar3"
	| "Hotbar4"
	| "Hotbar5"
	| "HotbarPrev"
	| "HotbarNext"

local KEY_BINDINGS: { [Enum.KeyCode]: Action } = {
	[Enum.KeyCode.Space] = "Jump",
	[Enum.KeyCode.ButtonA] = "Jump",
	[Enum.KeyCode.LeftShift] = "Dash",
	[Enum.KeyCode.RightShift] = "Dash",
	[Enum.KeyCode.ButtonB] = "Dash",
	[Enum.KeyCode.ButtonR2] = "Attack",
	[Enum.KeyCode.Q] = "Mine",
	[Enum.KeyCode.ButtonR1] = "Mine",
	[Enum.KeyCode.F] = "UseItem",
	[Enum.KeyCode.ButtonL1] = "UseItem",
	[Enum.KeyCode.B] = "Inventory",
	[Enum.KeyCode.ButtonSelect] = "Inventory",
	[Enum.KeyCode.J] = "Journal",
	[Enum.KeyCode.DPadUp] = "Journal",
	[Enum.KeyCode.M] = "Map",
	[Enum.KeyCode.DPadDown] = "Map",
	[Enum.KeyCode.One] = "Hotbar1",
	[Enum.KeyCode.Two] = "Hotbar2",
	[Enum.KeyCode.Three] = "Hotbar3",
	[Enum.KeyCode.Four] = "Hotbar4",
	[Enum.KeyCode.Five] = "Hotbar5",
	[Enum.KeyCode.DPadLeft] = "HotbarPrev",
	[Enum.KeyCode.DPadRight] = "HotbarNext",
}

local MOUSE_BINDINGS: { [Enum.UserInputType]: Action } = {
	[Enum.UserInputType.MouseButton1] = "Attack",
}

-- Actions that still work while a menu blocks gameplay.
local ALWAYS_ALLOWED: { [Action]: boolean } = {
	Inventory = true,
	Journal = true,
	Map = true,
}

local ActionInput = {}

ActionInput.began = Signal.new() :: Signal.Signal<Action>
ActionInput.ended = Signal.new() :: Signal.Signal<Action>

local downCount: { [Action]: number } = {}
local blockers: { [string]: boolean } = {}
local started = false

local function isBlocked(): boolean
	return next(blockers) ~= nil
end

local function press(action: Action)
	if isBlocked() and not ALWAYS_ALLOWED[action] then
		return
	end
	local count = (downCount[action] or 0) + 1
	downCount[action] = count
	if count == 1 then
		ActionInput.began:Fire(action)
	end
end

local function release(action: Action)
	local count = downCount[action]
	if not count then
		return
	end
	if count <= 1 then
		downCount[action] = nil
		ActionInput.ended:Fire(action)
	else
		downCount[action] = count - 1
	end
end

local function releaseAll()
	for action in table.clone(downCount) do
		downCount[action] = nil
		ActionInput.ended:Fire(action)
	end
end

local function actionFor(input: InputObject): Action?
	local byKey = KEY_BINDINGS[input.KeyCode]
	if byKey then
		return byKey
	end
	return MOUSE_BINDINGS[input.UserInputType]
end

-- Keys held when the input began, so a release always matches its press
-- even if the bindings or the blocked state changed in between.
local heldInputs: { [InputObject]: Action } = {}

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	local action = actionFor(input)
	if action and not heldInputs[input] then
		heldInputs[input] = action
		press(action)
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	local action = heldInputs[input]
	if action then
		heldInputs[input] = nil
		release(action)
	end
end

----------------------------------------------------------------------------
-- On-screen buttons. The action buttons show on touch screens; the Mochila
-- and Ciências buttons show everywhere and also work with a mouse click.
----------------------------------------------------------------------------

type ButtonSpec = {
	action: Action,
	label: string,
	icon: string,
	position: UDim2,
	size: number,
	color: Color3,
}

local TOUCH_BUTTONS: { ButtonSpec } = {
	{
		action = "Jump",
		label = "Pular",
		icon = "⬆️",
		position = UDim2.new(1, -96, 1, -96),
		size = 92,
		color = Color3.fromRGB(120, 200, 255),
	},
	{
		action = "Attack",
		label = "Atacar",
		icon = "⚔️",
		position = UDim2.new(1, -196, 1, -84),
		size = 70,
		color = Color3.fromRGB(255, 130, 140),
	},
	{
		action = "Dash",
		label = "Dash",
		icon = "💨",
		position = UDim2.new(1, -86, 1, -192),
		size = 62,
		color = Color3.fromRGB(190, 160, 255),
	},
	{
		action = "Mine",
		label = "Minerar",
		icon = "⛏️",
		position = UDim2.new(1, -180, 1, -160),
		size = 62,
		color = Color3.fromRGB(255, 205, 110),
	},
	{
		action = "UseItem",
		label = "Usar",
		icon = "✋",
		position = UDim2.new(1, -266, 1, -110),
		size = 58,
		color = Color3.fromRGB(140, 235, 180),
	},
}

local MENU_BUTTONS: { ButtonSpec } = {
	{
		action = "Map",
		label = "Mapa",
		icon = "🗺️",
		position = UDim2.new(1, -222, 0, 8),
		size = 64,
		color = Color3.fromRGB(140, 225, 170),
	},
	{
		action = "Inventory",
		label = "Mochila",
		icon = "🎒",
		position = UDim2.new(1, -150, 0, 8),
		size = 64,
		color = Color3.fromRGB(255, 190, 120),
	},
	{
		action = "Journal",
		label = "Ciências",
		icon = "📘",
		position = UDim2.new(1, -78, 0, 8),
		size = 64,
		color = Color3.fromRGB(150, 200, 255),
	},
}

-- Keyboard keys shown next to the button names on PC.
local KEY_HINTS: { [string]: string } = {
	Jump = "Espaço",
	Attack = "Clique",
	Dash = "Shift",
	Mine = "Q",
	UseItem = "F",
	Inventory = "B",
	Journal = "J",
	Map = "M",
}

local touchFrame: Frame? = nil
local buttonsByAction: { [Action]: GuiButton } = {}

local function makeButton(spec: ButtonSpec, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Name = spec.action .. "Button"
	button.AnchorPoint = Vector2.new(0, 0)
	button.Position = spec.position
	button.Size = UDim2.fromOffset(spec.size, spec.size)
	button.BackgroundColor3 = spec.color
	button.BackgroundTransparency = 0.15
	button.AutoButtonColor = true
	button.Text = ""
	button.Selectable = false

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 3
	stroke.Transparency = 0.2
	stroke.Parent = button

	local icon = Instance.new("TextLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromScale(1, 0.62)
	icon.Position = UDim2.fromScale(0, 0.06)
	icon.Text = spec.icon
	icon.TextScaled = true
	icon.Font = Enum.Font.FredokaOne
	icon.TextColor3 = Color3.new(1, 1, 1)
	icon.Parent = button

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.26)
	label.Position = UDim2.fromScale(0, 0.66)
	local key = KEY_HINTS[spec.action]
	label.Text = if key and UserInputService.KeyboardEnabled
		then `{spec.label} ({key})`
		else spec.label
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.6
	label.Parent = button

	-- Press and release, so holding a button (like Minerar) works.
	local activeInputs: { [InputObject]: boolean } = {}
	button.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if
			(kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
			and not activeInputs[input]
		then
			activeInputs[input] = true
			press(spec.action)
		end
	end)
	local function finish(input: InputObject)
		if activeInputs[input] then
			activeInputs[input] = nil
			release(spec.action)
		end
	end
	button.InputEnded:Connect(finish)
	-- A finger that slides off the button still lets go of the action.
	UserInputService.InputEnded:Connect(finish)

	button.Parent = parent
	buttonsByAction[spec.action] = button
	return button
end

local function updateTouchVisibility()
	local frame = touchFrame
	if frame then
		local lastInput = UserInputService:GetLastInputType()
		-- Shown on phones and on PC (with the key in the label), so new
		-- players can see every action; hidden while playing on a gamepad.
		local onGamepad = lastInput.Name:sub(1, 7) == "Gamepad"
		frame.Visible = not onGamepad
	end
end

local function buildGui()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "ActionButtons"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Buttons keep a comfortable size on small and big screens.
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function rescale()
		local viewport = Workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(viewport.X, viewport.Y) / 420, 0.75, 1.5)
	end
	rescale()
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	local menus = Instance.new("Frame")
	menus.Name = "Menus"
	menus.BackgroundTransparency = 1
	menus.Size = UDim2.fromScale(1, 1)
	menus.Parent = gui
	for _, spec in MENU_BUTTONS do
		makeButton(spec, menus)
	end

	local touch = Instance.new("Frame")
	touch.Name = "Touch"
	touch.BackgroundTransparency = 1
	touch.Size = UDim2.fromScale(1, 1)
	touch.Parent = gui
	touchFrame = touch
	for _, spec in TOUCH_BUTTONS do
		makeButton(spec, touch)
	end
	updateTouchVisibility()
	UserInputService.LastInputTypeChanged:Connect(updateTouchVisibility)

	gui.Parent = playerGui
end

----------------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------------

function ActionInput.start()
	if started then
		return
	end
	started = true

	-- The Select button opens Roblox's menu navigation by default; we use it
	-- for the backpack instead. Menus set GuiService.SelectedObject
	-- themselves when they open with a gamepad.
	GuiService.AutoSelectGuiEnabled = false

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(heldInputs)
		releaseAll()
	end)
	task.spawn(buildGui)
end

function ActionInput.onBegan(action: Action, callback: () -> ()): Signal.Connection
	ActionInput.start()
	return ActionInput.began:Connect(function(fired: Action)
		if fired == action then
			callback()
		end
	end)
end

function ActionInput.onEnded(action: Action, callback: () -> ()): Signal.Connection
	ActionInput.start()
	return ActionInput.ended:Connect(function(fired: Action)
		if fired == action then
			callback()
		end
	end)
end

function ActionInput.isDown(action: Action): boolean
	return downCount[action] ~= nil
end

-- Stop gameplay actions while a menu (or a cutscene) is open.
function ActionInput.block(reason: string)
	blockers[reason] = true
	-- Let go of anything held, so you do not keep mining behind a menu.
	for action in table.clone(downCount) do
		if not ALWAYS_ALLOWED[action] then
			downCount[action] = nil
			ActionInput.ended:Fire(action)
		end
	end
end

function ActionInput.unblock(reason: string)
	blockers[reason] = nil
end

function ActionInput.isBlocked(): boolean
	return isBlocked()
end

-- The on-screen button for an action, if it has one (to add a cooldown
-- ring or a badge, for example).
function ActionInput.getButton(action: Action): GuiButton?
	return buttonsByAction[action]
end

return ActionInput
