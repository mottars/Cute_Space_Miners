--!strict
-- Lava hurts: anyone standing on (or in) lava terrain takes damage a few
-- times a second. The volcano's lava pools and the Earth's glowing core
-- are both CrackedLava terrain.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Gravity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gravity"))

local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))

local LavaSystem = {}

local CHECK_EVERY = 0.3 -- seconds
local PROBE = 6 -- studs below the body centre
local DAMAGE = 12
local WARN_GAP = 4 -- seconds between warnings

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { Workspace.Terrain }
terrainOnly.IgnoreWater = true

local warnedAt: { [Player]: number } = {}

local function check(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end
	local up = Gravity.upAt(root.Position, root.CFrame.UpVector)
	local hit = Workspace:Raycast(root.Position + up, -up * (PROBE + 1), terrainOnly)
	if not hit or hit.Material ~= Enum.Material.CrackedLava then
		return
	end
	humanoid:TakeDamage(DAMAGE)
	local now = os.clock()
	if now - (warnedAt[player] or 0) > WARN_GAP then
		warnedAt[player] = now
		NotifySystem.send(player, "Ai! A lava queima! 🔥", "warning")
	end
end

function LavaSystem.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		warnedAt[player] = nil
	end)
	while true do
		task.wait(CHECK_EVERY)
		for _, player in Players:GetPlayers() do
			check(player)
		end
	end
end

return LavaSystem
