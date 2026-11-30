--!strict
-- Builds the world from code: a tiny round Earth covered in cute trees,
-- flowers, rocks and crystals, a spawn pad at the north pole, and the Sun
-- far away in the sky.
--
-- Everything is generated from Planets.luau with a fixed random seed, so the
-- world looks the same every time and nothing has to be modelled by hand yet.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gravity = require(Shared:WaitForChild("Gravity"))
local Planets = require(Shared:WaitForChild("Planets"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

type PlanetDefinition = Planets.PlanetDefinition
type StarDefinition = Planets.StarDefinition

local World = {}

local LEAF_COLORS = {
	Color3.fromRGB(255, 153, 204), -- pink
	Color3.fromRGB(140, 235, 190), -- mint
	Color3.fromRGB(255, 190, 120), -- peach
	Color3.fromRGB(190, 160, 255), -- lavender
	Color3.fromRGB(255, 232, 110), -- lemon
}

local FLOWER_COLORS = {
	Color3.fromRGB(255, 90, 140),
	Color3.fromRGB(255, 220, 60),
	Color3.fromRGB(120, 200, 255),
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(200, 120, 255),
}

local ROCK_COLORS = {
	Color3.fromRGB(170, 160, 190),
	Color3.fromRGB(150, 150, 170),
	Color3.fromRGB(190, 175, 165),
}

local CRYSTAL_COLORS = {
	Color3.fromRGB(80, 230, 255), -- cyan
	Color3.fromRGB(255, 90, 220), -- magenta
	Color3.fromRGB(150, 110, 255), -- violet
}

local TRUNK_COLOR = Color3.fromRGB(150, 100, 75)
local SPAWN_COLOR = Color3.fromRGB(255, 245, 250)
local SPAWN_RADIUS = 5

-- Roblox draws a big ball as a mesh of flat faces, and a coarser one from far
-- away, so the visible ground can sit about a stud below the true sphere.
-- Anything standing on the planet reaches this far below the surface so it
-- never looks like it is floating.
local SURFACE_SINK = 1.5

-- Decorations stay out of this cone around the north pole (the spawn pad).
local SPAWN_CLEARANCE_DOT = 0.97

local function pick<T>(rng: Random, list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function newPart(
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Small decorations the character should walk through, not stand on.
local function makeDecorative(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- Uniformly random direction on a sphere.
local function randomDirection(rng: Random): Vector3
	local z = rng:NextNumber(-1, 1)
	local theta = rng:NextNumber(0, 2 * math.pi)
	local ring = math.sqrt(1 - z * z)
	return Vector3.new(ring * math.cos(theta), z, ring * math.sin(theta))
end

-- A random direction that keeps away from the spawn pad.
local function randomSurfaceDirection(rng: Random): Vector3
	for _ = 1, 20 do
		local direction = randomDirection(rng)
		if direction.Y < SPAWN_CLEARANCE_DOT then
			return direction
		end
	end
	return -Vector3.yAxis
end

-- A CFrame standing on the planet surface, "up" pointing away from the centre.
local function surfaceCFrame(
	planet: PlanetDefinition,
	direction: Vector3,
	height: number,
	spin: number
): CFrame
	local up = direction.Unit
	local look = CFrame.fromAxisAngle(up, spin) * VectorMath.anyPerpendicular(up)
	return VectorMath.lookAlong(planet.position + up * (planet.radius + height), look, up)
end

-- Cylinders in Roblox run along X; this turns them to run along Y.
local CYLINDER_UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local function buildTree(rng: Random, base: CFrame, parent: Instance)
	local tree = Instance.new("Model")
	tree.Name = "Tree"

	local trunkHeight = rng:NextNumber(5, 9)
	local trunk = newPart(
		"Trunk",
		Enum.PartType.Cylinder,
		Vector3.new(trunkHeight + SURFACE_SINK, 1.4, 1.4),
		TRUNK_COLOR,
		Enum.Material.Wood,
		tree
	)
	trunk.CFrame = base * CFrame.new(0, (trunkHeight - SURFACE_SINK) / 2, 0) * CYLINDER_UPRIGHT

	local leafColor = pick(rng, LEAF_COLORS)
	local crownSize = rng:NextNumber(6, 8.5)
	local crown = newPart(
		"Leaves",
		Enum.PartType.Ball,
		Vector3.one * crownSize,
		leafColor,
		Enum.Material.SmoothPlastic,
		tree
	)
	crown.CFrame = base * CFrame.new(0, trunkHeight + crownSize * 0.3, 0)

	for side = -1, 1, 2 do
		local puffSize = crownSize * rng:NextNumber(0.5, 0.65)
		local puff = newPart(
			"Leaves",
			Enum.PartType.Ball,
			Vector3.one * puffSize,
			leafColor:Lerp(Color3.new(1, 1, 1), 0.15),
			Enum.Material.SmoothPlastic,
			tree
		)
		puff.CFrame = base
			* CFrame.new(
				side * crownSize * 0.45,
				trunkHeight + crownSize * 0.1,
				rng:NextNumber(-1, 1)
			)
	end

	tree.PrimaryPart = trunk
	tree.Parent = parent
end

local function buildFlower(rng: Random, base: CFrame, parent: Instance)
	local stemHeight = rng:NextNumber(0.8, 1.6)
	local stem = newPart(
		"Stem",
		Enum.PartType.Cylinder,
		Vector3.new(stemHeight + SURFACE_SINK, 0.25, 0.25),
		Color3.fromRGB(70, 170, 70),
		Enum.Material.SmoothPlastic,
		parent
	)
	stem.CFrame = base * CFrame.new(0, (stemHeight - SURFACE_SINK) / 2, 0) * CYLINDER_UPRIGHT
	makeDecorative(stem)

	local head = newPart(
		"Flower",
		Enum.PartType.Ball,
		Vector3.one * rng:NextNumber(0.8, 1.2),
		pick(rng, FLOWER_COLORS),
		Enum.Material.SmoothPlastic,
		parent
	)
	head.CFrame = base * CFrame.new(0, stemHeight, 0)
	makeDecorative(head)
end

local function buildRock(rng: Random, base: CFrame, parent: Instance)
	local size = Vector3.new(rng:NextNumber(3, 6), rng:NextNumber(3, 5), rng:NextNumber(3, 6))
	local rock = newPart(
		"Rock",
		Enum.PartType.Block,
		size,
		pick(rng, ROCK_COLORS),
		Enum.Material.Slate,
		parent
	)
	local tilt = CFrame.Angles(rng:NextNumber(-0.3, 0.3), 0, rng:NextNumber(-0.3, 0.3))
	rock.CFrame = base * CFrame.new(0, size.Y / 2 - SURFACE_SINK, 0) * tilt
end

local function buildCrystalCluster(rng: Random, base: CFrame, parent: Instance)
	local cluster = Instance.new("Model")
	cluster.Name = "CrystalCluster"
	-- Used by the mining system in a later step.
	cluster:SetAttribute("Resource", "Crystal")

	local color = pick(rng, CRYSTAL_COLORS)
	for index = 1, 3 do
		local height = rng:NextNumber(3, 6.5)
		local shard = newPart(
			"Shard",
			Enum.PartType.Block,
			Vector3.new(1, height + SURFACE_SINK, 1),
			color,
			Enum.Material.Neon,
			cluster
		)
		local lean =
			CFrame.Angles(rng:NextNumber(-0.5, 0.5), index * 2.1, rng:NextNumber(-0.5, 0.5))
		shard.CFrame = base
			* lean
			* CFrame.new(0, (height - SURFACE_SINK) / 2, 0)
			* CFrame.Angles(0, math.pi / 4, 0)
	end

	cluster.Parent = parent
end

local function buildPlanet(planet: PlanetDefinition, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = planet.name
	-- Small worlds are always sent to every player, so they are visible from
	-- far away even with StreamingEnabled.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local surface = newPart(
		"Surface",
		Enum.PartType.Ball,
		Vector3.one * planet.radius * 2,
		planet.groundColor,
		planet.groundMaterial,
		model
	)
	surface.Position = planet.position
	surface:SetAttribute("SurfaceGravity", planet.surfaceGravity)
	surface:SetAttribute("InfluenceRadius", planet.influenceRadius)
	CollectionService:AddTag(surface, Gravity.TAG)
	model.PrimaryPart = surface

	local decorations = Instance.new("Folder")
	decorations.Name = "Decorations"
	decorations.Parent = model

	local rng = Random.new(planet.seed)
	local function place(count: number, build: (Random, CFrame, Instance) -> ())
		for _ = 1, count do
			local base = surfaceCFrame(
				planet,
				randomSurfaceDirection(rng),
				0,
				rng:NextNumber(0, 2 * math.pi)
			)
			build(rng, base, decorations)
		end
	end

	place(planet.trees, buildTree)
	place(planet.flowers, buildFlower)
	place(planet.rocks, buildRock)
	place(planet.crystals, buildCrystalCluster)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "EarthSpawn"
	spawn.Shape = Enum.PartType.Cylinder
	spawn.Size = Vector3.new(SURFACE_SINK * 2, SPAWN_RADIUS * 2, SPAWN_RADIUS * 2)
	spawn.CFrame = CFrame.new(
		planet.position + Vector3.yAxis * (planet.radius + 0.5 - SURFACE_SINK)
	) * CYLINDER_UPRIGHT
	spawn.Color = SPAWN_COLOR
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	spawn.Parent = model

	model.Parent = parent
	return model
end

local function buildStar(star: StarDefinition, around: Vector3, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = star.name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local body = newPart(
		"Body",
		Enum.PartType.Ball,
		Vector3.one * star.radius * 2,
		star.color,
		Enum.Material.Neon,
		model
	)
	-- Sit where the lighting says the sun is, so shadows match what you see.
	body.Position = around + Lighting:GetSunDirection() * star.distance
	makeDecorative(body)
	model.PrimaryPart = body

	model.Parent = parent
	return model
end

-- Studio's default "Baseplate" template ships a baseplate and a spawn pad
-- that would sit inside the Earth. They are removed when the game runs
-- (the saved place file is not changed).
local function removeTemplateLeftovers()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			descendant:Destroy()
		end
	end
end

local solarSystem: Folder? = nil

-- The Earth and its spawn pad are built in init() so they exist before the
-- first player's character spawns.
function World.init()
	-- Planets provide gravity instead (see Gravity.luau).
	Workspace.Gravity = 0
	removeTemplateLeftovers()

	local folder = Instance.new("Folder")
	folder.Name = "SolarSystem"
	folder.Parent = Workspace
	solarSystem = folder

	buildPlanet(Planets.Earth, folder)
end

-- The Sun waits for start(), after LightingSystem has set the time of day
-- that decides where the sun is in the sky.
function World.start()
	local folder = solarSystem
	if folder then
		buildStar(Planets.Sun, Planets.Earth.position, folder)
	end

	-- Characters wait (CharacterAutoLoads is off in default.project.json)
	-- until the world exists, so nobody spawns into empty space.
	Players.CharacterAutoLoads = true
	for _, player in Players:GetPlayers() do
		if not player.Character then
			task.spawn(player.LoadCharacter, player)
		end
	end
end

return World
