--!strict
-- A small readout in the corner: which world you are on and how strong its
-- gravity is where you stand, in g (1 g = the Earth's surface). Jump and
-- watch it drop; dig down and watch it change with the planet's core.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))

local Client = script.Parent.Parent
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))

local UPDATE_INTERVAL = 0.1

local GravityHudController = {}

local function formatNumber(value: number, decimals: number): string
	local text = string.format(`%.{decimals}f`, value)
	return (string.gsub(text, "%.", ","))
end

function GravityHudController.start()
	local gui = Theme.screen("GravityHud", 2)

	local panel = Theme.panel("Readout", UDim2.fromOffset(190, 52), gui)
	panel.Position = UDim2.fromOffset(12, 12)
	panel.BackgroundTransparency = 0.25
	Theme.padding(panel, 6)

	local world = Theme.label("World", "", UDim2.new(1, 0, 0.5, 0), panel)
	world.TextXAlignment = Enum.TextXAlignment.Left

	local strength = Theme.label("Strength", "", UDim2.new(1, 0, 0.5, 0), panel)
	strength.Position = UDim2.fromScale(0, 0.5)
	strength.TextXAlignment = Enum.TextXAlignment.Left
	strength.TextColor3 = Theme.Colors.TextSoft

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < UPDATE_INTERVAL then
			return
		end
		elapsed = 0

		local root = CharacterState.root
		if not root then
			panel.Visible = false
			return
		end
		panel.Visible = true

		local position = root.Position
		local g = Gravity.accelerationAt(position).Magnitude / Config.Gravity.OneG
		local body = Gravity.dominantBody(position)
		local bodyId = if body then body:GetAttribute("BodyId") else nil
		world.Text = if typeof(bodyId) == "string" then GameData.displayName(bodyId) else "Espaço"

		local text = `Gravidade {formatNumber(g, 2)} g`
		if body then
			local depth = Gravity.radiusOf(body) - (body.Position - position).Magnitude
			if depth > 8 then
				-- Below the body's mean surface (sea level on the Earth).
				text ..= ` · ↓{math.floor(depth)}`
			end
		end
		strength.Text = text
	end)
end

return GravityHudController
