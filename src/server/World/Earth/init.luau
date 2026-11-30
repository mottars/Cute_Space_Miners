--!strict
-- Builds the Earth: terrain, biomes, the village and everything living on
-- it. PLACEHOLDER: a plain green ball with a spawn pad, until the Earth team
-- replaces it with the real world (see docs/ARCHITECTURE.md).

local Types = require(script.Parent.Parent:WaitForChild("Types"))

local Earth = {}

local SPAWN_RADIUS = 5

function Earth.build(context: Types.BodyContext)
	local ground = context.model:FindFirstChild("Ground") :: Folder

	local surface = Instance.new("Part")
	surface.Name = "Surface"
	surface.Shape = Enum.PartType.Ball
	surface.Size = Vector3.one * context.radius * 2
	surface.Position = context.center
	surface.Color = Color3.fromRGB(110, 214, 92)
	surface.Material = Enum.Material.Grass
	surface.Anchored = true
	surface.Parent = ground

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "EarthSpawn"
	spawn.Shape = Enum.PartType.Cylinder
	spawn.Size = Vector3.new(3, SPAWN_RADIUS * 2, SPAWN_RADIUS * 2)
	spawn.CFrame = CFrame.new(context.center + Vector3.yAxis * (context.radius - 1))
		* CFrame.Angles(0, 0, math.pi / 2)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = context.model
end

-- Biome name at a direction from the Earth's centre (see ARCHITECTURE.md).
function Earth.biomeAt(_direction: Vector3): string
	return "meadow"
end

return Earth
