--!strict
-- Everything that grows or lies on the Earth outside the village: trees,
-- flowers, grass, bushes, mushrooms, rocks, shells, ice, snowmen, corals,
-- the volcano's glowing lava and the AlienLandingSite marker in the valley.
-- All placed on the real ground with raycasts, from a fixed seed.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local Flora = require(script.Parent:WaitForChild("Flora"))
local Geo = require(script.Parent:WaitForChild("Geo"))
local Heightmap = require(script.Parent:WaitForChild("Heightmap"))
local Layout = require(script.Parent:WaitForChild("Layout"))
local Palette = require(script.Parent:WaitForChild("Palette"))
local Parts = require(script.Parent:WaitForChild("Parts"))
local Pickups = require(script.Parent:WaitForChild("Pickups"))
local Placement = require(script.Parent:WaitForChild("Placement"))

local Decorations = {}

local rgb = Palette.rgb
local R = Layout.SEA_RADIUS
local TAU = 2 * math.pi
local HOT_FOREST = math.sin(math.rad(42)) -- pines replace candy trees beyond this latitude

local function set(...: string): { [string]: boolean }
	local result = {}
	for _, name in { ... } do
		result[name] = true
	end
	return result
end

local function studs(degrees: number): number
	return degrees * Geo.DEG * R
end

local function notFresh(ground: Placement.Ground): boolean
	return not Heightmap.isFreshWater(ground.direction)
end

-- The marker where the story's alien digger lands, in the middle of the
-- valley. The spot around it is kept clear.
local function landingSite(parent: Instance)
	local ground = Placement.ground(Layout.VALLEY)
	local marker = Parts.marker(
		parent,
		"AlienLandingSite",
		Placement.standing(ground, 0, 0, 0) * CFrame.new(0, 0.1, 0),
		Vector3.new(4, 0.2, 4)
	)
	CollectionService:AddTag(marker, Tags.AlienLandingSite)
	Placement.keepOut(Layout.VALLEY, 16)
end

-- Glowing lava in the crater, embers and a soft plume of smoke.
local function volcano(parent: Instance)
	local folder = Parts.folder(parent, "Vulcao")
	local ground = Placement.ground(Layout.VOLCANO)
	local base = Placement.standing(ground, 0, 0, 0)
	local pool = Parts.cylinder(
		folder,
		"Lava",
		1.4,
		studs(Layout.VOLCANO_LAVA_DEG) * 2 + 3,
		base * CFrame.new(0, 0.3, 0),
		rgb(255, 120, 50),
		Enum.Material.Neon
	)
	Parts.quiet(pool)
	Parts.light(pool, rgb(255, 140, 70), 45, 3)
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Color = ColorSequence.new(rgb(255, 230, 120), rgb(255, 90, 40))
	embers.LightEmission = 1
	embers.Rate = 10
	embers.Lifetime = NumberRange.new(1, 2)
	embers.Speed = NumberRange.new(4, 9)
	embers.SpreadAngle = Vector2.new(30, 30)
	embers.Acceleration = -base.UpVector * 4
	embers.Size = NumberSequence.new(0.6, 0)
	embers.Parent = pool
	local plume = Parts.marker(folder, "Plume", base * CFrame.new(0, 8, 0), Vector3.new(4, 1, 4))
	local smoke = Instance.new("Smoke")
	smoke.Color = rgb(210, 200, 220)
	smoke.Opacity = 0.16
	smoke.RiseVelocity = 7
	smoke.Size = 10
	smoke.Parent = plume
	Placement.keepOut(Layout.VOLCANO, studs(Layout.VOLCANO_LAVA_DEG) + 3)
end

type Rule = {
	spec: Placement.Spec,
	build: (Placement.Ground, Random) -> (),
}

-- Builds everything. Returns the CFrames of the trees' bases (sticks fall
-- under them).
function Decorations.build(
	parent: Instance,
	pickups: Instance,
	rng: Random,
	step: () -> ()
): { CFrame }
	local markers = Parts.folder(parent, "Marcadores")
	local trees = Parts.folder(parent, "Arvores")
	local plants = Parts.folder(parent, "Plantas")
	local rocks = Parts.folder(parent, "Pedras")
	local snow = Parts.folder(parent, "Neve")
	local sea = Parts.folder(parent, "Mar")
	local treeBases: { CFrame } = {}

	landingSite(markers)
	volcano(parent)

	local function standing(ground: Placement.Ground, blend: number, sink: number): CFrame
		return Placement.standing(ground, rng:NextNumber(0, TAU), blend, sink)
	end
	local function addTree(base: CFrame)
		table.insert(treeBases, base)
	end

	local candy = function(ground: Placement.Ground, random: Random)
		local base = standing(ground, 0.15, 0.9)
		if math.abs(ground.direction.X) > HOT_FOREST then
			Flora.pine(trees, base, random, ground.biome == "snow")
		else
			Flora.candyTree(trees, base, random)
		end
		addTree(base)
	end

	local rules: { Rule } = {
		-- Trees.
		{
			spec = { count = 115, biomes = set("forest"), spacing = 6, maxSlope = 32, margin = 3 },
			build = candy,
		},
		{
			spec = {
				count = 36,
				biomes = set("meadow", "valley"),
				spacing = 9,
				maxSlope = 30,
				margin = 4,
			},
			build = candy,
		},
		{
			spec = {
				count = 22,
				biomes = set("meadow", "forest"),
				around = Layout.VILLAGE,
				radius = 160,
				minRadius = 72,
				spacing = 8,
				maxSlope = 30,
				margin = 4,
			},
			build = candy,
		},
		{
			spec = { count = 10, biomes = set("forest"), spacing = 7, maxSlope = 28, margin = 3 },
			build = function(ground, random)
				local base = standing(ground, 0.15, 0.8)
				local _, spots = Flora.fruitTree(trees, base, random)
				for _, spot in spots do
					Pickups.fruit(pickups, spot)
				end
				addTree(base)
			end,
		},
		{
			spec = {
				count = 60,
				biomes = set("mountain", "snow"),
				spacing = 6,
				maxSlope = 36,
				maxHeight = 62,
				margin = 3,
			},
			build = function(ground, random)
				local base = standing(ground, 0.1, 0.8)
				Flora.pine(
					trees,
					base,
					random,
					ground.biome == "snow" or ground.height > Layout.SNOW_LINE - 6
				)
				addTree(base)
			end,
		},
		{
			spec = { count = 28, biomes = set("beach"), spacing = 7, maxSlope = 30, margin = 3 },
			build = function(ground, random)
				local base = standing(ground, 0.2, 0.8)
				Flora.palm(trees, base, random)
				addTree(base)
			end,
		},
		{
			spec = { count = 30, biomes = set("desert"), spacing = 8, maxSlope = 30, margin = 3 },
			build = function(ground, random)
				Flora.cactus(trees, standing(ground, 0.2, 0.6), random)
			end,
		},

		-- Flowers, grass, bushes and mushrooms.
		{
			spec = {
				count = 100,
				biomes = set("meadow", "forest", "valley"),
				spacing = 3,
				maxSlope = 35,
				margin = 1,
			},
			build = function(ground, random)
				Flora.flowerPatch(plants, standing(ground, 0.7, 0.15), random)
			end,
		},
		{
			spec = {
				count = 30,
				biomes = set("meadow", "forest"),
				around = Layout.VILLAGE,
				radius = 140,
				minRadius = 26,
				spacing = 3,
				maxSlope = 35,
				margin = 1.5,
			},
			build = function(ground, random)
				Flora.flowerPatch(plants, standing(ground, 0.7, 0.15), random)
			end,
		},
		{
			spec = {
				count = 60,
				biomes = set("meadow", "forest", "valley"),
				spacing = 3.5,
				maxSlope = 35,
				margin = 2,
			},
			build = function(ground, random)
				Flora.bush(plants, standing(ground, 0.5, 0.5), random)
			end,
		},
		{
			spec = {
				count = 100,
				biomes = set("meadow", "forest", "valley", "beach"),
				spacing = 2,
				maxSlope = 40,
				margin = 1,
			},
			build = function(ground, random)
				Flora.grassClump(plants, standing(ground, 0.8, 0.1), random)
			end,
		},
		{
			spec = { count = 28, biomes = set("forest"), spacing = 2.5, maxSlope = 35, margin = 1 },
			build = function(ground, random)
				Flora.mushroom(plants, standing(ground, 0.6, 0.1), random, false)
			end,
		},
		{
			spec = {
				count = 9,
				around = Layout.VALLEY,
				radius = studs(Layout.VALLEY_RADIUS_DEG + 4),
				minRadius = 24,
				spacing = 8,
				maxSlope = 35,
				margin = 3,
			},
			build = function(ground, random)
				Flora.mushroom(plants, standing(ground, 0.3, 0.4), random, true)
			end,
		},
		{
			spec = {
				count = 24,
				around = Layout.VALLEY,
				radius = studs(Layout.VALLEY_RADIUS_DEG),
				spacing = 3,
				maxSlope = 40,
				margin = 1,
			},
			build = function(ground, random)
				Flora.flowerPatch(plants, standing(ground, 0.7, 0.15), random)
			end,
		},

		-- Rocks and boulders.
		{
			spec = {
				count = 55,
				biomes = set("mountain", "desert", "beach", "meadow", "snow", "volcano"),
				spacing = 3,
				maxSlope = 45,
				margin = 2,
			},
			build = function(ground, random)
				local size = random:NextNumber(1.6, 3.6)
				local color = if ground.biome == "volcano" then rgb(120, 100, 130) else nil
				Flora.rock(rocks, standing(ground, 0.6, size * 0.08), random, size, color)
			end,
		},
		{
			spec = {
				count = 22,
				biomes = set("mountain", "meadow", "desert"),
				spacing = 7,
				maxSlope = 35,
				margin = 4,
			},
			build = function(ground, random)
				local size = random:NextNumber(5, 9)
				Flora.rock(rocks, standing(ground, 0.4, size * 0.1), random, size, nil)
			end,
		},

		-- Beaches.
		{
			spec = { count = 30, biomes = set("beach"), spacing = 2, maxSlope = 30, margin = 1 },
			build = function(ground, random)
				Flora.shell(plants, standing(ground, 0.8, 0.05), random)
			end,
		},
		{
			spec = { count = 14, biomes = set("beach"), spacing = 2, maxSlope = 30, margin = 1 },
			build = function(ground, random)
				Flora.starfish(plants, standing(ground, 0.8, 0.05), random)
			end,
		},

		-- The poles.
		{
			spec = { count = 30, biomes = set("snow"), spacing = 4, maxSlope = 40, margin = 2 },
			build = function(ground, random)
				Flora.iceCrystal(snow, standing(ground, 0.5, 0.4), random)
			end,
		},
		{
			spec = {
				count = 3,
				biomes = set("snow"),
				around = Layout.PLACES.polo_norte,
				radius = 70,
				spacing = 6,
				maxSlope = 20,
				margin = 3,
			},
			build = function(ground)
				Flora.snowman(snow, standing(ground, 0, 0.3))
			end,
		},
		{
			spec = {
				count = 2,
				biomes = set("snow"),
				around = Layout.PLACES.polo_sul,
				radius = 70,
				spacing = 6,
				maxSlope = 20,
				margin = 3,
			},
			build = function(ground)
				Flora.snowman(snow, standing(ground, 0, 0.3))
			end,
		},
		{
			spec = {
				count = 1,
				biomes = set("snow"),
				around = Layout.PLACES.polo_norte,
				radius = 50,
				spacing = 10,
				maxSlope = 15,
				margin = 3,
				tries = 120,
			},
			build = function(ground)
				Flora.igloo(snow, standing(ground, 0, 0.5))
			end,
		},

		-- Under the sea, near the coasts.
		{
			spec = {
				count = 36,
				biomes = set("ocean", "beach"),
				wet = true,
				minDepth = 1.5,
				maxDepth = 9,
				spacing = 3,
				maxSlope = 45,
				accept = notFresh,
			},
			build = function(ground, random)
				Flora.coral(sea, standing(ground, 0.5, 0.3), random)
			end,
		},
		{
			spec = {
				count = 30,
				biomes = set("ocean"),
				wet = true,
				minDepth = 3,
				maxDepth = 12,
				spacing = 3,
				maxSlope = 45,
				accept = notFresh,
			},
			build = function(ground, random)
				Flora.kelp(sea, standing(ground, 0.3, 0.3), random)
			end,
		},
	}

	for _, rule in rules do
		Placement.scatter(rng, rule.spec, rule.build)
		step()
	end
	return treeBases
end

return Decorations
