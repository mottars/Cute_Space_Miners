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
local Layout = require(script:WaitForChild("Layout"))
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

	-- Each stage is protected: a bug in one must not stop players from
	-- spawning (World waits for this function before letting them in).
	local function attempt(label: string, work: () -> ()): boolean
		local ok, problem = pcall(work)
		if not ok then
			warn(`[Earth] {label} failed: {problem}`)
		end
		return ok
	end

	Placement.init(context.center)
	local heightmapOk = attempt("heightmap", function()
		Heightmap.build(step)
	end)
	local heightmapDone = os.clock()

	-- Start from empty terrain, whatever the place file had.
	Workspace.Terrain:Clear()
	local chunks, mode = 0, "none"
	local terrainOk = heightmapOk
		and attempt("terrain", function()
			TerrainWriter.applyLook()
			local stats = TerrainWriter.write(context.center, step)
			chunks, mode = stats.chunks, stats.mode
		end)
	if not terrainOk then
		-- Plain grass ball, so there is still somewhere to stand.
		Workspace.Terrain:FillBall(
			context.center,
			context.radius + Layout.VILLAGE_HEIGHT,
			Enum.Material.Grass
		)
	end
	local terrainDone = os.clock()

	local decorations = context.model:FindFirstChild("Decorations") or context.model
	local pickups = Parts.folder(decorations, "Coletaveis")
	local partsBefore = Parts.count
	local trees: { CFrame } = {}
	local villageOk = attempt("village", function()
		trees = Village.build(context.model, decorations, pickups, Random.new(1001))
	end)
	if not villageOk and not context.model:FindFirstChildWhichIsA("SpawnLocation") then
		local fallback = Instance.new("SpawnLocation")
		fallback.Name = "EarthSpawn"
		fallback.Size = Vector3.new(8, 1, 8)
		fallback.CFrame = CFrame.new(
			context.center + Layout.VILLAGE * (context.radius + Layout.VILLAGE_HEIGHT + 0.5)
		)
		fallback.Anchored = true
		fallback.Neutral = true
		fallback.Duration = 0
		fallback.Parent = context.model
	end
	step()
	attempt("decorations", function()
		for _, base in Decorations.build(decorations, pickups, Random.new(2002), step) do
			table.insert(trees, base)
		end
	end)
	attempt("ores", function()
		Ores.build(Parts.folder(decorations, "Minerios"), Random.new(3003), step)
	end)
	attempt("pickups", function()
		Pickups.scatter(pickups, Random.new(4004), trees)
	end)
	local parts = Parts.count - partsBefore

	local finished = os.clock()
	print(
		string.format(
			"[Earth] heightmap %.1fs, terrain %.1fs (%d chunks, %s), things %.1fs, total %.1fs; %d parts",
			heightmapDone - startedAt,
			terrainDone - heightmapDone,
			chunks,
			mode,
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
