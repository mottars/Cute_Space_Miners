--!strict
-- Water that flows into the holes you dig on the Earth.
--
--   * The water table: below WATER_TABLE (a sphere a little above sea
--     level), the ground is soaked. Every hole dug below it fills with
--     water up to that level, wherever you are.
--   * Spilling: dig next to the sea, a river or a lake (or next to a hole
--     that already has water) and the water pours in, running down and
--     sideways through the holes and tunnels you dug, never up past its
--     own level.
--
-- Water only spreads into cells that players dug (the list `dug`), so the
-- natural terrain never floods by itself. Cells are the 4-stud terrain
-- voxels.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))

local GroundWater = {}

local VOXEL = 4
local EARTH_CENTER = Vector3.zero -- the Earth sits at the world origin
local earth = GameData.bodies.earth
local SEA_RADIUS = if earth then earth.radius else 240
-- Studs above sea level where the soaked ground starts.
GroundWater.WATER_TABLE = SEA_RADIUS + 2
local EARTH_REACH = SEA_RADIUS * 1.5 -- digs farther than this are not on the Earth
local MAX_FILL = 300 -- cells filled by one dig, at most
local WAVE_DELAY = 0.06 -- seconds between flow steps, so you see it run
local MIN_WATER = 0.05 -- occupancy that counts as water

local dug: { [string]: Vector3 } = {} -- key -> cell centre
local wet: { [string]: number } = {} -- key -> water level (radius) of a dug cell

local NEIGHBOURS = {
	Vector3.new(1, 0, 0),
	Vector3.new(-1, 0, 0),
	Vector3.new(0, 1, 0),
	Vector3.new(0, -1, 0),
	Vector3.new(0, 0, 1),
	Vector3.new(0, 0, -1),
}

local function cellOf(position: Vector3): Vector3
	return Vector3.new(
		math.floor(position.X / VOXEL),
		math.floor(position.Y / VOXEL),
		math.floor(position.Z / VOXEL)
	)
end

local function keyOf(cell: Vector3): string
	return `{cell.X},{cell.Y},{cell.Z}`
end

local function centerOf(cell: Vector3): Vector3
	return (cell + Vector3.one * 0.5) * VOXEL
end

local function height(position: Vector3): number
	return (position - EARTH_CENTER).Magnitude
end

-- Fills the empty part of one cell with water (solid ground stays).
local function pour(cell: Vector3)
	local corner = cell * VOXEL
	local region = Region3.new(corner, corner + Vector3.one * VOXEL)
	local ok = pcall(function()
		Workspace.Terrain:ReplaceMaterial(region, VOXEL, Enum.Material.Air, Enum.Material.Water)
	end)
	if not ok then
		Workspace.Terrain:FillBlock(
			CFrame.new(centerOf(cell)),
			Vector3.one * VOXEL,
			Enum.Material.Water
		)
	end
end

type Source = { cell: Vector3, level: number }

-- Runs the water from `sources` through the dug cells, a step at a time.
local function flow(sources: { Source })
	local wave = sources
	local filled = 0
	while #wave > 0 and filled < MAX_FILL do
		local nextWave: { Source } = {}
		for _, source in wave do
			for _, step in NEIGHBOURS do
				local cell = source.cell + step
				local key = keyOf(cell)
				local center = dug[key]
				if center and (wet[key] or -math.huge) < source.level - 0.5 then
					if height(center) <= source.level + 0.5 then
						wet[key] = source.level
						pour(cell)
						filled += 1
						table.insert(nextWave, { cell = cell, level = source.level })
						if filled >= MAX_FILL then
							break
						end
					end
				end
			end
			if filled >= MAX_FILL then
				break
			end
		end
		wave = nextWave
		if #wave > 0 then
			task.wait(WAVE_DELAY)
		end
	end
end

-- Call right after a hole of `radius` studs was dug at `point` (the terrain
-- there is already air).
function GroundWater.afterDig(point: Vector3, radius: number)
	if height(point) > EARTH_REACH then
		return
	end
	-- 1. Remember the cells the hole emptied.
	local low = cellOf(point - Vector3.one * radius)
	local high = cellOf(point + Vector3.one * radius)
	local sources: { Source } = {}
	for x = low.X, high.X do
		for y = low.Y, high.Y do
			for z = low.Z, high.Z do
				local cell = Vector3.new(x, y, z)
				local center = centerOf(cell)
				if (center - point).Magnitude <= radius + 1 then
					local key = keyOf(cell)
					dug[key] = center
					wet[key] = nil -- the dig took its water out
					if height(center) <= GroundWater.WATER_TABLE then
						-- Soaked ground: water seeps in right here.
						table.insert(
							sources,
							{ cell = cell - NEIGHBOURS[3], level = GroundWater.WATER_TABLE }
						)
					end
				end
			end
		end
	end

	-- 2. Water around the hole (sea, river, lake or a flooded hole) spills in.
	local corner = (low - Vector3.one) * VOXEL
	local region = Region3.new(corner, (high + Vector3.one * 2) * VOXEL)
	local ok, materials, occupancies = pcall(function()
		return Workspace.Terrain:ReadVoxels(region, VOXEL)
	end)
	if ok and materials and occupancies then
		local size: Vector3 = materials.Size
		for x = 1, size.X do
			for y = 1, size.Y do
				for z = 1, size.Z do
					if
						materials[x][y][z] == Enum.Material.Water
						and occupancies[x][y][z] > MIN_WATER
					then
						local cell = low - Vector3.one + Vector3.new(x - 1, y - 1, z - 1)
						local center = centerOf(cell)
						local level = height(center) + VOXEL * (occupancies[x][y][z] - 0.5)
						local known = wet[keyOf(cell)]
						table.insert(
							sources,
							{ cell = cell, level = math.max(level, known or level) }
						)
					end
				end
			end
		end
	end

	if #sources > 0 then
		task.spawn(flow, sources)
	end
end

return GroundWater
