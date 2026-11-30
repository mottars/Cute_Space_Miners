--!strict
-- Small messages that pop up at the top of the screen and fade away:
-- "+3 Pedra", "Nova ciência: Cerâmica!", "Precisa de uma picareta de bronze".
--
--   Notify.show("Nova ciência: Vidro!", "science")
--
-- The server sends them with the "Notify.Show" remote (see
-- Controllers/NotifyController), so server systems can tell a player things
-- without any UI code.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent:WaitForChild("Theme"))

export type Kind = "info" | "good" | "warning" | "bad" | "science" | "item"

local KIND_COLORS: { [string]: Color3 } = {
	info = Theme.Colors.PanelLight,
	good = Color3.fromRGB(70, 150, 100),
	warning = Color3.fromRGB(170, 120, 40),
	bad = Color3.fromRGB(170, 60, 80),
	science = Color3.fromRGB(70, 110, 190),
	item = Color3.fromRGB(150, 80, 150),
}

local MAX_VISIBLE = 4
local SHOW_SECONDS = 3.2

local Notify = {}

local container: Frame? = nil

local function getContainer(): Frame
	if container and container.Parent then
		return container
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Theme.screen("Notifications", 50)

	local frame = Instance.new("Frame")
	frame.Name = "List"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 12)
	frame.Size = UDim2.new(0.6, 0, 0.5, 0)
	frame.BackgroundTransparency = 1
	frame.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = frame

	gui.Parent = playerGui
	container = frame
	return frame
end

local order = 0

function Notify.show(text: string, kind: Kind?)
	local list = getContainer()

	-- Drop the oldest messages when too many pile up.
	local shown = {}
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			table.insert(shown, child)
		end
	end
	table.sort(shown, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	while #shown >= MAX_VISIBLE do
		table.remove(shown, 1):Destroy()
	end

	order += 1
	local toast = Theme.panel("Toast", UDim2.new(1, 0, 0, 40))
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.LayoutOrder = order
	toast.BackgroundColor3 = KIND_COLORS[kind or "info"] or KIND_COLORS.info
	Theme.padding(toast, 8)

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 24)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Font = Theme.Font
	label.TextSize = 22
	label.TextWrapped = true
	label.TextColor3 = Theme.Colors.Text
	label.Text = text
	label.Parent = toast

	toast.Parent = list

	task.delay(SHOW_SECONDS, function()
		if not toast.Parent then
			return
		end
		local info = TweenInfo.new(0.4)
		TweenService:Create(toast, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		local outline = toast:FindFirstChildOfClass("UIStroke")
		if outline then
			TweenService:Create(outline, info, { Transparency = 1 }):Play()
		end
		task.wait(0.45)
		toast:Destroy()
	end)
end

return Notify
