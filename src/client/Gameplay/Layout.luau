--!strict
-- Where the gameplay HUD and menus may go without covering the buttons
-- drawn by Input/ActionInput: Mochila and Ciências at the top right, and
-- the touch action buttons at the bottom right (only on touch screens).
--
-- Our ScreenGuis use IgnoreGuiInset = true (like ActionInput's) and a
-- UIScale of Layout.scale(), so every size in our UI is in "design units"
-- (screen pixels / scale). Functions here answer in those units.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Signal = require(
	game:GetService("ReplicatedStorage")
		:WaitForChild("Shared")
		:WaitForChild("Util")
		:WaitForChild("Signal")
)

local ActionInput = require(script.Parent.Parent:WaitForChild("Input"):WaitForChild("ActionInput"))

local MARGIN = 8
local TOUCH_ACTIONS: { ActionInput.Action } = { "Jump", "Attack", "Dash", "Mine", "UseItem" }
local MENU_ACTIONS: { ActionInput.Action } = { "Inventory", "Journal" }

export type Rect = { x: number, y: number, w: number, h: number }

local Layout = {}

Layout.MARGIN = MARGIN
-- Fires when the screen size or the visible buttons change.
Layout.changed = Signal.new() :: Signal.Signal<()>

local started = false
local queued = false

-- Same rule as ActionInput's buttons, so our UI grows with them.
function Layout.scale(): number
	local viewport = Workspace.CurrentCamera.ViewportSize
	return math.clamp(math.min(viewport.X, viewport.Y) / 420, 0.75, 1.5)
end

-- A ScreenGui for our HUD or menus, already scaled like ActionInput.
function Layout.screen(name: string, displayOrder: number): (ScreenGui, UIScale)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder
	local scale = Instance.new("UIScale")
	scale.Scale = Layout.scale()
	scale.Parent = gui
	Layout.changed:Connect(function()
		scale.Scale = Layout.scale()
	end)
	return gui, scale
end

local function isShown(gui: GuiObject): boolean
	local current: Instance? = gui
	while current and current:IsA("GuiObject") do
		if not current.Visible then
			return false
		end
		current = current.Parent
	end
	return true
end

-- The size of a ScreenGui in design units.
function Layout.canvas(gui: ScreenGui): Vector2
	return gui.AbsoluteSize / Layout.scale()
end

-- Left edge of the visible touch buttons in `gui`'s design units, or nil.
function Layout.touchLeft(gui: ScreenGui): number?
	local left: number? = nil
	for _, action in TOUCH_ACTIONS do
		local button = ActionInput.getButton(action)
		if button and isShown(button) then
			local x = button.AbsolutePosition.X
			left = if left then math.min(left, x) else x
		end
	end
	if not left then
		return nil
	end
	return (left - gui.AbsolutePosition.X) / Layout.scale()
end

-- Where menus may start: below the topbar and the Mochila/Ciências buttons.
function Layout.top(gui: ScreenGui): number
	local scale = Layout.scale()
	local inset = GuiService:GetGuiInset()
	local top = (if gui.IgnoreGuiInset then inset.Y / scale else 0) + MARGIN
	for _, action in MENU_ACTIONS do
		local button = ActionInput.getButton(action)
		if button and isShown(button) then
			local bottom = (
				button.AbsolutePosition.Y
				+ button.AbsoluteSize.Y
				- gui.AbsolutePosition.Y
			) / scale
			top = math.max(top, bottom + MARGIN)
		end
	end
	return top
end

-- A rectangle for a menu panel of at most maxW × maxH, centred in the free
-- area: below the top buttons and left of the touch buttons.
function Layout.panelRect(gui: ScreenGui, maxW: number, maxH: number): Rect
	local canvas = Layout.canvas(gui)
	local top = Layout.top(gui)
	local right = canvas.X - MARGIN
	local touch = Layout.touchLeft(gui)
	if touch then
		right = math.min(right, touch - MARGIN)
	end
	local availableW = math.max(right - MARGIN, 200)
	local availableH = math.max(canvas.Y - MARGIN - top, 160)
	local w = math.min(maxW, availableW)
	local h = math.min(maxH, availableH)
	return {
		x = MARGIN + (availableW - w) / 2,
		y = top + (availableH - h) / 2,
		w = w,
		h = h,
	}
end

-- Horizontal centre for something `width` wide at the bottom of the screen
-- (the hotbar): the middle, unless the touch buttons are in the way.
function Layout.bottomCenterX(gui: ScreenGui, width: number): number
	local canvas = Layout.canvas(gui)
	local center = canvas.X / 2
	local touch = Layout.touchLeft(gui)
	if touch then
		center = math.min(center, touch - MARGIN - width / 2)
	end
	return math.max(center, MARGIN + width / 2)
end

local function queueChanged()
	if queued then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		Layout.changed:Fire()
	end)
end

function Layout.start()
	if started then
		return
	end
	started = true
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(queueChanged)
	UserInputService.LastInputTypeChanged:Connect(function()
		-- ActionInput shows or hides its touch buttons on this too.
		task.defer(queueChanged)
	end)
	-- ActionInput builds its buttons in the background: follow them once
	-- they exist.
	task.spawn(function()
		for _ = 1, 40 do
			local jump = ActionInput.getButton("Jump")
			local inventory = ActionInput.getButton("Inventory")
			if jump and inventory then
				for _, button in { jump, inventory } do
					button:GetPropertyChangedSignal("AbsolutePosition"):Connect(queueChanged)
					local parent = button.Parent
					if parent and parent:IsA("GuiObject") then
						parent:GetPropertyChangedSignal("Visible"):Connect(queueChanged)
					end
				end
				queueChanged()
				return
			end
			task.wait(0.5)
		end
	end)
end

return Layout
