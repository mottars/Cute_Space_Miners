--!strict
-- The quest tracker, top-left under the gravity readout: the current
-- mission, what to do and the progress ("2/3"). It reads the player's
-- Quest* attributes (kept by Server/Systems/QuestSystem) and bounces when a
-- mission is completed.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Client = script.Parent.Parent
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))

local QuestController = {}

local function stringAttribute(player: Player, name: string): string
	local value = player:GetAttribute(name)
	return if typeof(value) == "string" then value else ""
end

local function numberAttribute(player: Player, name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

function QuestController.start()
	local player = Players.LocalPlayer
	local gui = Theme.screen("QuestTracker", 2)

	local panel = Theme.panel("Quest", UDim2.fromOffset(250, 70), gui)
	panel.Position = UDim2.fromOffset(12, 80)
	panel.BackgroundTransparency = 0.25
	panel.Visible = false
	Theme.padding(panel, 6)
	local scale = Instance.new("UIScale")
	scale.Parent = panel

	local header = Theme.label("Header", "Missão", UDim2.new(1, -44, 0, 14), panel)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextColor3 = Theme.Colors.Accent

	local count = Theme.label("Count", "", UDim2.new(0, 44, 0, 14), panel)
	count.AnchorPoint = Vector2.new(1, 0)
	count.Position = UDim2.fromScale(1, 0)
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextColor3 = Theme.Colors.Good

	local title = Theme.label("Title", "", UDim2.new(1, 0, 0, 20), panel)
	title.Position = UDim2.fromOffset(0, 15)
	title.TextXAlignment = Enum.TextXAlignment.Left

	local hint = Theme.label("Hint", "", UDim2.new(1, 0, 0, 22), panel)
	hint.Position = UDim2.fromOffset(0, 36)
	hint.Font = Enum.Font.Gotham
	hint.TextWrapped = true
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextYAlignment = Enum.TextYAlignment.Top
	hint.TextColor3 = Theme.Colors.TextSoft

	local function refresh()
		local titleText = stringAttribute(player, "QuestTitle")
		panel.Visible = titleText ~= ""
		title.Text = titleText
		hint.Text = stringAttribute(player, "QuestHint")
		local index = numberAttribute(player, "QuestIndex")
		local total = numberAttribute(player, "QuestTotal")
		header.Text = if total > 0 then `Missão {index} de {total}` else "Missão"
		local goal = numberAttribute(player, "QuestGoal")
		count.Text = if goal > 1 then `{numberAttribute(player, "QuestCurrent")}/{goal}` else ""
	end

	local lastDone = numberAttribute(player, "QuestDoneAt")
	local function celebrate()
		local doneAt = numberAttribute(player, "QuestDoneAt")
		if doneAt <= lastDone then
			return
		end
		lastDone = doneAt
		if Workspace:GetServerTimeNow() - doneAt > 5 then
			return
		end
		scale.Scale = 1.15
		TweenService
			:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
				Scale = 1,
			})
			:Play()
		panel.BackgroundColor3 = Theme.Colors.Good
		TweenService:Create(panel, TweenInfo.new(0.8), { BackgroundColor3 = Theme.Colors.Panel })
			:Play()
	end

	for _, name in
		{ "QuestTitle", "QuestHint", "QuestIndex", "QuestTotal", "QuestCurrent", "QuestGoal" }
	do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	player:GetAttributeChangedSignal("QuestDoneAt"):Connect(celebrate)
	refresh()

	gui.Parent = player:WaitForChild("PlayerGui")
end

return QuestController
