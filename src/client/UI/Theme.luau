--!strict
-- The look of every menu and HUD element: soft pastel panels, round corners,
-- white outlines and a chunky rounded font, to match the cute visuals.
-- Build UI through these helpers so everything looks like one game.

local Theme = {}

Theme.Font = Enum.Font.FredokaOne
Theme.BodyFont = Enum.Font.Gotham

Theme.Colors = table.freeze({
	Panel = Color3.fromRGB(46, 38, 82), -- deep violet, like a night sky
	PanelLight = Color3.fromRGB(78, 66, 130),
	Text = Color3.fromRGB(255, 255, 255),
	TextSoft = Color3.fromRGB(215, 205, 245),
	Accent = Color3.fromRGB(255, 150, 200), -- candy pink
	AccentBlue = Color3.fromRGB(120, 200, 255),
	Good = Color3.fromRGB(130, 230, 150),
	Warning = Color3.fromRGB(255, 205, 110),
	Bad = Color3.fromRGB(255, 120, 130),
	Outline = Color3.fromRGB(255, 255, 255),
	Locked = Color3.fromRGB(120, 115, 140),
})

Theme.CornerRadius = UDim.new(0, 14)
Theme.Padding = 10

local function corner(parent: GuiObject, radius: UDim?)
	local uiCorner = Instance.new("UICorner")
	uiCorner.CornerRadius = radius or Theme.CornerRadius
	uiCorner.Parent = parent
end

local function stroke(parent: GuiObject, thickness: number?, transparency: number?)
	local uiStroke = Instance.new("UIStroke")
	uiStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	uiStroke.Color = Theme.Colors.Outline
	uiStroke.Thickness = thickness or 2
	uiStroke.Transparency = transparency or 0.35
	uiStroke.Parent = parent
end

function Theme.padding(parent: GuiObject, pixels: number?)
	local amount = UDim.new(0, pixels or Theme.Padding)
	local uiPadding = Instance.new("UIPadding")
	uiPadding.PaddingTop = amount
	uiPadding.PaddingBottom = amount
	uiPadding.PaddingLeft = amount
	uiPadding.PaddingRight = amount
	uiPadding.Parent = parent
end

-- A rounded panel with a soft outline.
function Theme.panel(name: string, size: UDim2, parent: Instance?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.BackgroundColor3 = Theme.Colors.Panel
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0
	corner(frame)
	stroke(frame)
	frame.Parent = parent
	return frame
end

-- A text label in the game font.
function Theme.label(name: string, text: string, size: UDim2, parent: Instance?): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = size
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = Theme.Font
	label.TextColor3 = Theme.Colors.Text
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = parent
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 28
	limit.MinTextSize = 10
	limit.Parent = label
	return label
end

-- A rounded button. Connect to .Activated for clicks, taps and gamepad A.
function Theme.button(name: string, text: string, size: UDim2, parent: Instance?): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Size = size
	button.BackgroundColor3 = Theme.Colors.Accent
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Text = text
	button.Font = Theme.Font
	button.TextColor3 = Theme.Colors.Text
	button.TextScaled = true
	button.TextWrapped = true
	corner(button)
	stroke(button, 2, 0.2)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 24
	limit.MinTextSize = 10
	limit.Parent = button
	button.Parent = parent
	return button
end

-- A full-screen ScreenGui for a menu or HUD layer.
function Theme.screen(name: string, displayOrder: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 1
	return gui
end

Theme.corner = corner
Theme.stroke = stroke

return Theme
