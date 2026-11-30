--!strict
-- Builds the Earth: a round world of smooth Terrain (sea, rivers, a lake,
-- beaches, meadows, forests, the valley, desert, mountains, poles and a
-- volcano), the village with its spawn, and everything that grows, lies or
-- glitters on it. Animals are added by AnimalSystem once the world is
-- ready.
--
-- Steps (all from fixed seeds, so every server gets the same world):
--   Heightmap      the shape of the land, biomes and water levels
--   TerrainWriter  writes the core, rock and the surface shell as Terrain
--   Village        plaza, spawn, buildings, houses, bridge, fruit trees
--   Decorations    trees, flowers, rocks, ice, corals, volcano, markers
--   Ores           ore nodes where their hints say
--   Pickups        sticks, pebbles and fiber to pick up

local Workspace = game:GetService("Workspace")

local Types = require(script.Parent.Parent:WaitForChild("Types"))

local Decorations = require(script:WaitForChild("Decorations"))
local Heightmap = require(script:WaitForChild("Heightmap"))
local Ores = require(script:WaitForChild("Ores"))
local Parts = require(script:WaitForChild("Parts"))
local Pickups = require(script:WaitForChild("Pickups"))
local Placement = require(script:WaitForChild("Placement"))
local TerrainWriter = require(script:WaitForChild("TerrainWriter"))
local Village = require(script:WaitForChild("Village"))

local Earth = {}

local SLICE = 0.08 -- seconds of work before letting the server breathe
local PART_BUDGET = 7000

function Earth.build(context: Types.BodyContext)
	local startedAt = os.clock()
	local sliceStart = startedAt
	local function step()
		if os.clock() - sliceStart > SLICE then
			task.wait()
			sliceStart = os.clock()
		end
	end

	Placement.init(context.center)
	Heightmap.build(step)
	local heightmapDone = os.clock()

	-- Start from empty terrain, whatever the place file had.
	Workspace.Terrain:Clear()
	TerrainWriter.applyLook()
	local terrain = TerrainWriter.write(context.center, step)
	local terrainDone = os.clock()

	local decorations = context.model:FindFirstChild("Decorations") or context.model
	local pickups = Parts.folder(decorations, "Coletaveis")
	local partsBefore = Parts.count
	local trees = Village.build(context.model, decorations, pickups, Random.new(1001))
	step()
	local wildTrees = Decorations.build(decorations, pickups, Random.new(2002), step)
	for _, base in wildTrees do
		table.insert(trees, base)
	end
	Ores.build(Parts.folder(decorations, "Minerios"), Random.new(3003), step)
	Pickups.scatter(pickups, Random.new(4004), trees)
	local parts = Parts.count - partsBefore

	local finished = os.clock()
	print(
		string.format(
			"[Earth] heightmap %.1fs, terrain %.1fs (%d chunks, %s), things %.1fs, total %.1fs; %d parts",
			heightmapDone - startedAt,
			terrainDone - heightmapDone,
			terrain.chunks,
			terrain.mode,
			finished - terrainDone,
			finished - startedAt,
			parts
		)
	)
	if parts > PART_BUDGET * 0.9 then
		warn(`[Earth] {parts} parts: close to the budget of {PART_BUDGET}`)
	end
end

-- Biome name at a direction from the Earth's centre: "ocean", "beach",
-- "meadow", "forest", "desert", "mountain", "snow", "volcano", "valley" or
-- "village". Works before the Earth is built (the map is computed on
-- demand).
function Earth.biomeAt(direction: Vector3): string
	return Heightmap.biomeAt(direction)
end

return Earth
