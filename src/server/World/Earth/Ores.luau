--!strict
-- Ore nodes (tag OreNode): a round rock with crystals or specks in the
-- resource's colour, bigger and shinier the rarer it is. Attributes:
-- Resource, Amount (hits left) and MaxAmount. Each resource sits where its
-- "where" hint in Data/resources.json tells players to look.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Tags = require(Shared:WaitForChild("Tags"))

local Geo = require(script.Parent:WaitForChild("Geo"))
local Heightmap = require(script.Parent:WaitForChild("Heightmap"))
local Layout = require(script.Parent:WaitForChild("Layout"))
local Palette = require(script.Parent:WaitForChild("Palette"))
local Parts = require(script.Parent:WaitForChild("Parts"))
local Placement = require(script.Parent:WaitForChild("Placement"))

local Ores = {}

local rgb = Palette.rgb
local R = Layout.SEA_RADIUS
local TAU = 2 * math.pi
local ROCK = rgb(186, 176, 200)
local WHITE = Color3.new(1, 1, 1)

-- How each resource looks: "crystal" (prisms), "nugget" (shiny lumps) or
-- "speck" (little balls), and the rock's material.
type Look = { kind: string, material: Enum.Material?, rockTint: number? }
local LOOKS: { [string]: Look } = {
	pedra = { kind = "speck", rockTint = 0 },
	argila = { kind = "speck", material = Enum.Material.Mud, rockTint = 0.8 },
	areia = { kind = "speck", material = Enum.Material.Sand, rockTint = 0.85 },
	carvao = { kind = "speck", rockTint = 0.25 },
	cobre = { kind = "nugget", rockTint = 0.2 },
	estanho = { kind = "speck", material = Enum.Material.Pebble, rockTint = 0.5 },
	sal = { kind = "crystal", material = Enum.Material.Salt, rockTint = 0.6 },
	calcario = { kind = "speck", material = Enum.Material.Limestone, rockTint = 0.7 },
	gelo = { kind = "crystal", material = Enum.Material.Ice, rockTint = 0.75 },
	ferro = { kind = "nugget", rockTint = 0.35 },
	quartzo = { kind = "crystal", rockTint = 0.1 },
	ouro = { kind = "nugget", rockTint = 0.1 },
	bauxita = { kind = "speck", material = Enum.Material.Ground, rockTint = 0.55 },
	enxofre = { kind = "crystal", rockTint = 0.3 },
	obsidiana = { kind = "crystal", material = Enum.Material.Basalt, rockTint = 0.5 },
	terras_raras = { kind = "crystal", rockTint = 0.15 },
	astralita = { kind = "crystal", rockTint = 0.2 },
}

-- A CFrame at `position` whose UpVector is `up`.
local function alongUp(position: Vector3, up: Vector3): CFrame
	local side = if math.abs(up.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	local right = side:Cross(up).Unit
	return CFrame.fromMatrix(position, right, up, right:Cross(up))
end

-- Visible and minable, but nobody trips on it.
local function gem<T>(part: T): T
	local basePart = part :: any
	basePart.CanCollide = false
	basePart.CanTouch = false
	basePart.CastShadow = false
	return part
end

-- Builds one ore node standing on `ground`.
-- A fallen log: wood to reuse without cutting living trees.
local function fallenLog(parent: Instance, ground: Placement.Ground, rng: Random): Model
	local model = Parts.model(nil, "Tronco_caido")
	local base = Placement.standing(ground, rng:NextNumber(0, TAU), 0.8, 0)
	local length = rng:NextNumber(5, 7.5)
	local thick = rng:NextNumber(1.4, 1.9)
	local lying = base * CFrame.new(0, thick * 0.4, 0) * CFrame.Angles(math.pi / 2, 0, 0)
	local log =
		Parts.cylinder(model, "Log", length, thick, lying, Palette.TRUNK, Enum.Material.Wood)
	Parts.quiet(log)
	-- Pale cut ends and a little moss, so it reads as a log from afar.
	for _, side in { -1, 1 } do
		Parts.quiet(
			Parts.cylinder(
				model,
				"Ring",
				0.12,
				thick * 0.92,
				lying * CFrame.new(0, side * length / 2, 0),
				rgb(236, 205, 150),
				Enum.Material.Wood
			)
		)
	end
	Parts.quiet(
		Parts.ball(
			model,
			"Moss",
			thick * 0.7,
			base * CFrame.new(rng:NextNumber(-1, 1), thick * 0.85, 0),
			rgb(120, 200, 110),
			Enum.Material.Grass
		)
	)
	local amount = 4
	model.PrimaryPart = log
	model:SetAttribute("Resource", "madeira")
	model:SetAttribute("Amount", amount)
	model:SetAttribute("MaxAmount", amount)
	CollectionService:AddTag(model, Tags.OreNode)
	model.Parent = parent
	return model
end

function Ores.node(parent: Instance, resource: string, ground: Placement.Ground, rng: Random): Model
	if resource == "madeira" then
		return fallenLog(parent, ground, rng)
	end
	local data = GameData.resources[resource]
	local rarity = if data then data.rarity else 1
	local look: Look = LOOKS[resource] or { kind = "speck" }
	local color = GameData.colorOf(resource)
	local diameter = 2.4 + rarity * 0.7
	local buried = 0.28

	local model = Parts.model(nil, "Minerio_" .. resource)
	local base = Placement.standing(ground, rng:NextNumber(0, TAU), 0.5, 0)
	local center = base * CFrame.new(0, diameter * (0.5 - buried), 0)
	local rock = Parts.ball(
		model,
		"Rock",
		diameter,
		center * CFrame.Angles(0, rng:NextNumber(0, TAU), 0),
		ROCK:Lerp(color, look.rockTint or 0.3),
		look.material or Enum.Material.Rock
	)
	Parts.quiet(rock)
	-- A smaller lump beside it, so it does not look like a perfect ball.
	Parts.quiet(
		Parts.ball(
			model,
			"Lump",
			diameter * 0.6,
			center * CFrame.new(diameter * 0.38, -diameter * 0.12, diameter * 0.15),
			ROCK:Lerp(color, (look.rockTint or 0.3) * 0.8),
			look.material or Enum.Material.Rock
		)
	)

	local count = 3 + rarity
	local glowing = rarity >= 4
	for index = 1, count do
		-- A point on the upper part of the rock.
		local angle = index / count * TAU + rng:NextNumber(-0.4, 0.4)
		local tilt = rng:NextNumber(0.25, 1.0)
		local outward = Vector3.new(
			math.cos(angle) * math.sin(tilt),
			math.cos(tilt),
			math.sin(angle) * math.sin(tilt)
		)
		local gemColor = color
		if resource == "astralita" then
			gemColor = if index % 2 == 0 then rgb(90, 240, 255) else rgb(190, 120, 255)
		end
		local surface = center.Position + center:VectorToWorldSpace(outward) * diameter * 0.42
		local frame = alongUp(surface, center:VectorToWorldSpace(outward))
		if look.kind == "crystal" then
			local height = rng:NextNumber(1.1, 1.8) * (0.8 + rarity * 0.18)
			local width = height * 0.32
			local crystal = Parts.block(
				model,
				"Crystal",
				Vector3.new(width, height, width),
				frame * CFrame.new(0, height * 0.3, 0) * CFrame.Angles(0, math.pi / 4, 0),
				gemColor,
				if glowing or resource == "quartzo" then Enum.Material.Neon else Enum.Material.Glass
			)
			gem(crystal)
			if not glowing and resource ~= "quartzo" then
				crystal.Transparency = 0.15
			end
		elseif look.kind == "nugget" then
			local size = rng:NextNumber(0.6, 0.95) * (0.8 + rarity * 0.12)
			local nugget = Parts.ball(model, "Nugget", size, frame, gemColor, Enum.Material.Metal)
			nugget.Reflectance = 0.25
			gem(nugget)
		else
			gem(
				Parts.ball(
					model,
					"Speck",
					rng:NextNumber(0.5, 0.8),
					frame,
					gemColor:Lerp(WHITE, 0.1)
				)
			)
		end
	end

	if glowing then
		Parts.light(rock, color, 10 + rarity * 2, 1.2)
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "Sparkles"
		sparkles.Color = if resource == "astralita"
			then ColorSequence.new(rgb(90, 240, 255), rgb(200, 130, 255))
			else ColorSequence.new(color:Lerp(WHITE, 0.4))
		sparkles.LightEmission = 1
		sparkles.Rate = 4
		sparkles.Lifetime = NumberRange.new(1, 1.6)
		sparkles.Speed = NumberRange.new(0.5, 1.5)
		sparkles.SpreadAngle = Vector2.new(60, 60)
		sparkles.Size = NumberSequence.new(0.45, 0)
		sparkles.Parent = rock
	end
	if resource == "astralita" then
		-- A faint column of light, so the rare crystal can be found from afar.
		local column = Parts.cylinder(
			model,
			"LightColumn",
			40,
			0.8,
			base * CFrame.new(0, 20, 0),
			rgb(150, 230, 255),
			Enum.Material.Neon
		)
		column.Transparency = 0.6
		column.CanCollide = false
		column.CanQuery = false
		Parts.quiet(column)
	end

	local amount = 3 + rarity
	model.PrimaryPart = rock
	model:SetAttribute("Resource", resource)
	model:SetAttribute("Amount", amount)
	model:SetAttribute("MaxAmount", amount)
	CollectionService:AddTag(model, Tags.OreNode)
	model.Parent = parent
	return model
end

-- Placement rules ------------------------------------------------------------

type Rule = {
	id: string,
	count: number,
	near: number?, -- how many of `count` go within a short walk of the village
	biomes: { string }?,
	around: Vector3?,
	degrees: number?, -- radius around `around`
	minDegrees: number?,
	river: string?, -- "bank" (dry, beside a river) or "bed" (under its water)
	minHeight: number?,
	hot: boolean?, -- only at low latitudes
	maxSlope: number?, -- degrees (38 by default)
}

local RULES: { Rule } = {
	{
		id = "pedra",
		count = 28,
		near = 10,
		biomes = { "meadow", "forest", "mountain", "valley", "beach" },
	},
	{ id = "argila", count = 14, near = 6, river = "bank" },
	{ id = "areia", count = 12, near = 6, biomes = { "beach" } },
	{ id = "areia", count = 8, biomes = { "desert" } },
	{ id = "carvao", count = 14, biomes = { "mountain" } },
	{
		id = "cobre",
		count = 12,
		near = 4,
		biomes = { "meadow", "forest", "mountain" },
		minHeight = 7,
	},
	{ id = "estanho", count = 10, near = 4, river = "bed" },
	{ id = "sal", count = 8, around = Layout.SALT_FLAT, degrees = Layout.SALT_FLAT_DEG },
	{ id = "sal", count = 5, near = 5, biomes = { "beach" } },
	{
		id = "calcario",
		count = 12,
		around = Layout.CLIFFS,
		degrees = Layout.CLIFFS_DEG + 3,
		maxSlope = 70,
	},
	{ id = "calcario", count = 6, near = 2, biomes = { "mountain", "valley", "beach" } },
	{ id = "madeira", count = 18, near = 8, biomes = { "forest", "meadow" } },
	{ id = "gelo", count = 16, biomes = { "snow" } },
	{ id = "ferro", count = 12, biomes = { "mountain" } },
	{ id = "quartzo", count = 8, biomes = { "mountain" }, minHeight = 16 },
	{ id = "ouro", count = 6, near = 2, river = "bed" },
	{ id = "bauxita", count = 10, near = 3, biomes = { "forest" }, hot = true },
	{
		id = "enxofre",
		count = 10,
		around = Layout.VOLCANO,
		degrees = Layout.VOLCANO_CRATER_DEG + 3,
		minDegrees = Layout.VOLCANO_LAVA_DEG + 1.2,
	},
	{
		id = "obsidiana",
		count = 8,
		around = Layout.VOLCANO,
		degrees = Layout.VOLCANO_RADIUS_DEG,
		minDegrees = Layout.VOLCANO_CRATER_DEG + 1,
	},
	{ id = "terras_raras", count = 5, biomes = { "mountain" }, minHeight = 12 },
	{
		id = "astralita",
		count = 6,
		around = Layout.VALLEY,
		degrees = Layout.VALLEY_RADIUS_DEG * 0.75,
		minDegrees = 4.5,
	},
}

local NEAR_RADIUS = 190 -- studs from the village
local riverPoints: { Heightmap.RiverPoint }? = nil

-- A spot beside a river ("bank") or on its bed ("bed").
local function riverSpot(rng: Random, kind: string, near: boolean): Placement.Ground?
	local points = riverPoints
	if not points then
		points = Heightmap.riverPoints(6)
		riverPoints = points
	end
	if #points == 0 then
		return nil
	end
	local village = Layout.VILLAGE
	local nearCos = math.cos(NEAR_RADIUS / R)
	local wet = kind == "bed"
	for _ = 1, 60 do
		local point = points[rng:NextInteger(1, #points)]
		if near and point.direction:Dot(village) < nearCos then
			continue
		end
		local across = point.direction:Cross(point.along)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local distance = if wet
			then rng:NextNumber(0, point.halfWidth * 0.55)
			else point.halfWidth + rng:NextNumber(2.5, 7)
		local direction = Placement.offset(point.direction, across * side, distance)
		if not Placement.isFree(direction, 3) then
			continue
		end
		local ground = Placement.ground(direction)
		if (ground.waterDepth > 0) ~= wet or ground.normal:Dot(ground.up) < 0.75 then
			continue
		end
		if wet and (ground.waterDepth > 6 or not Heightmap.isFreshWater(direction)) then
			continue
		end
		if Placement.isClear(ground.position, 4) then
			return ground
		end
	end
	return nil
end

local function spotFor(rng: Random, rule: Rule, near: boolean): Placement.Ground?
	local river = rule.river
	if river then
		return riverSpot(rng, river, near)
	end
	local biomes: { [string]: boolean }? = nil
	local list = rule.biomes
	if list then
		local set = {}
		for _, name in list do
			set[name] = true
		end
		biomes = set
	end
	local around = rule.around
	local degrees, minDegrees = rule.degrees, rule.minDegrees
	local radius = if degrees then degrees * Geo.DEG * R else nil
	local minRadius = if minDegrees then minDegrees * Geo.DEG * R else nil
	if near then
		around = Layout.VILLAGE
		radius = NEAR_RADIUS
		minRadius = 26
	end
	local hot = rule.hot
	return Placement.find(rng, {
		count = 1,
		biomes = biomes,
		around = around,
		radius = radius,
		minRadius = minRadius,
		minHeight = rule.minHeight,
		maxSlope = rule.maxSlope or 38,
		spacing = 4,
		margin = 4,
		tries = if near then 80 else 50,
		accept = function(ground: Placement.Ground): boolean
			if hot and math.abs(ground.direction.X) > math.sin(math.rad(35)) then
				return false
			end
			-- Never in the lava.
			return ground.material ~= Enum.Material.CrackedLava
		end,
	})
end

-- Places every ore. Prints a warning when a resource ends up with fewer
-- nodes than planned (the map has changed and a rule needs a look).
function Ores.build(parent: Instance, rng: Random, step: () -> ())
	local placed: { [string]: number } = {}
	local planned: { [string]: number } = {}
	for _, rule in RULES do
		local near = rule.near or 0
		planned[rule.id] = (planned[rule.id] or 0) + rule.count
		for index = 1, rule.count do
			local ground = spotFor(rng, rule, index <= near)
			if not ground and index <= near then
				-- Nothing suitable close by: anywhere is better than nowhere.
				ground = spotFor(rng, rule, false)
			end
			if ground then
				Placement.reserve(ground.position, 4)
				Ores.node(parent, rule.id, ground, rng)
				placed[rule.id] = (placed[rule.id] or 0) + 1
			end
		end
		step()
	end
	for id, count in planned do
		local got = placed[id] or 0
		if got < count * 0.6 then
			warn(`[Earth] only {got} of {count} ore nodes of {id} found a spot`)
		end
	end
end

return Ores
