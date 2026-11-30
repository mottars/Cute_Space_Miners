--!strict
--!native
-- The shape of the Earth: height above sea level, biome, water and ground
-- material in every direction from its centre.
--
-- The height function mixes layered noise (math.noise) with the hand-made
-- map in Layout: continents, a mountain chain, the valley bowl, the volcano,
-- the desert, polar caps, the flat village and rivers carved from the
-- mountains to the sea. It is too slow to evaluate per terrain voxel, so
-- build() samples it once on a cube map (6 faces of N x N points) and the
-- terrain writer reads the grid (bilinear for heights).
--
-- Earth.biomeAt reads the same grid, so it always agrees with the terrain.

local Geo = require(script.Parent:WaitForChild("Geo"))
local Layout = require(script.Parent:WaitForChild("Layout"))
local Palette = require(script.Parent:WaitForChild("Palette"))

local Heightmap = {}

-- Grid points per cube face side (128 cells, about 2 to 4 studs apart).
local N = 129
Heightmap.N = N
local NN = N * N
local HALF_SPAN = (N - 1) / 2

local R = Layout.SEA_RADIUS
local DEG = Geo.DEG
local smooth = Geo.smooth
local lerp = Geo.lerp

Heightmap.BIOMES = {
	"ocean",
	"beach",
	"meadow",
	"forest",
	"valley",
	"desert",
	"mountain",
	"snow",
	"volcano",
	"village",
}
local OCEAN, BEACH, MEADOW, FOREST, VALLEY, DESERT, MOUNTAIN, SNOW, VOLCANO, VILLAGE =
	1, 2, 3, 4, 5, 6, 7, 8, 9, 10
Heightmap.BIOME_IDS = {} :: { [string]: number }
for id, name in Heightmap.BIOMES do
	Heightmap.BIOME_IDS[name] = id
end

-- Special places that pick their own ground material.
local ZONE_NONE, ZONE_MESA, ZONE_SALT, ZONE_CLIFFS, ZONE_CRATER, ZONE_LAVA = 0, 1, 2, 3, 4, 5

-- Fresh water (river or lake) over the ground, or a muddy bank beside it.
local FLAG_WATER, FLAG_BANK = 1, 2

-- How far river and lake banks reshape the land around them (studs).
local BANK_REACH = 34

-- The grid, filled by build().
local heights: { number } = {}
local waterLevels: { number } = {}
local biomeIds: { number } = {}
local materialIds: { number } = {}
local built = false
local building = false

Heightmap.minHeight = 0
Heightmap.maxHeight = 0

-- Precomputed features ---------------------------------------------------

local VILLAGE_DIR = Layout.VILLAGE
local VILLAGE_SURFACE = R + Layout.VILLAGE_HEIGHT
local MOUNTAIN_RADIUS = Layout.MOUNTAIN_RADIUS
local POLAR = Layout.POLAR_LATITUDE

type RiverData = {
	arcs: { Geo.Arc },
	levels: { { number } }, -- water level samples along each arc
	halfWidth: number,
	depth: number,
	reach: number, -- radians around the river that it reshapes
}
local rivers: { RiverData } = {}
local lakeLevel = 6

-- The land before rivers and lakes are carved: height, biome and zone.
local function natural(p: Vector3): (number, number, number)
	local latitude = math.deg(math.asin(math.clamp(p.X, -1, 1)))

	-- Continents: inside an arc of Layout.LAND is land. The direction is
	-- warped first so the coasts are not perfect circles.
	local pw = Geo.warp(p, 0.22, 11)
	local land = 0
	for _, entry in Layout.LAND do
		local radius = entry.radius
		if not Geo.arcFar(entry.arc, pw, radius * 1.15) then
			local d = Geo.arcDistance(entry.arc, pw)
			local value = 1 - smooth(0.35 * radius, 1.15 * radius, d)
			if value > land then
				land = value
			end
		end
	end
	local c = land + 0.36 * Geo.fbm(p, 2.6, 5, 1) - 0.5

	local h: number
	if c >= 0 then
		local inland = smooth(0.06, 0.5, c)
		local hills = 10 * math.max(0, Geo.fbm(p, 6.5, 4, 2) + 0.12) * inland
		h = 0.8 + 2.2 * smooth(0, 0.12, c) + 6 * inland + hills
	else
		h = 0.8 - 30 * smooth(0, 0.3, -c)
	end

	-- Mountain chain: ridged noise stretched north-south.
	local mountain = 0
	if not Geo.arcFar(Layout.MOUNTAIN_ARC, p, MOUNTAIN_RADIUS) then
		local dm = Geo.arcDistance(Layout.MOUNTAIN_ARC, p)
		mountain = (1 - smooth(0.35 * MOUNTAIN_RADIUS, MOUNTAIN_RADIUS, dm)) * smooth(-0.05, 0.1, c)
		if mountain > 0 then
			local pm = Geo.warp(p, 0.08, 11)
			local r1 = 1 - math.abs(math.noise(pm.X * 2.4 + 3.1, pm.Y * 7 + 7.7, pm.Z * 7 + 1.3))
			local r2 = 1 - math.abs(math.noise(pm.X * 5 + 8.1, pm.Y * 11 + 2.7, pm.Z * 11 + 6.3))
			local ridge = r1 ^ 6 * 0.8 + r2 ^ 6 * 0.2
			local bumps = 0.5 + 0.5 * Geo.fbm(p, 9, 3, 3)
			h += mountain * (4 + 58 * ridge * (0.55 + 0.45 * bumps))
		end
	end

	local zone = ZONE_NONE

	-- Desert: dunes, sandstone mesas and a salt flat.
	local desertDeg = Geo.angle(p, Layout.DESERT) / DEG
	local desert = 1 - smooth(Layout.DESERT_INNER_DEG, Layout.DESERT_OUTER_DEG, desertDeg)
	if desert > 0 and h > 0 then
		local dune = math.abs(math.noise(p.X * 9 + 1.7, p.Y * 3 + 4.2, p.Z * 9 + 8.4))
		h = lerp(h, 2.5 + 7 * dune * smooth(0, 0.3, c), desert)
		for _, mesa in Layout.MESAS do
			local a = Geo.angle(p, mesa.center)
			if a < mesa.radius then
				local mesaHeight = mesa.height * (1 - smooth(0.78 * mesa.radius, mesa.radius, a))
				if mesaHeight > h then
					h = mesaHeight
					zone = ZONE_MESA
				end
			end
		end
		local saltDeg = Geo.angle(p, Layout.SALT_FLAT) / DEG
		if saltDeg < Layout.SALT_FLAT_DEG + 1.5 then
			h = lerp(
				h,
				1.2,
				1 - smooth(Layout.SALT_FLAT_DEG - 1.5, Layout.SALT_FLAT_DEG + 1.5, saltDeg)
			)
			if saltDeg < Layout.SALT_FLAT_DEG then
				zone = ZONE_SALT
			end
		end
	end

	-- White cliffs: the land stays high right up to the sea.
	local cliffDeg = Geo.angle(p, Layout.CLIFFS) / DEG
	if cliffDeg < Layout.CLIFFS_DEG and c > -0.01 then
		local fade = 1 - smooth(Layout.CLIFFS_DEG - 4, Layout.CLIFFS_DEG, cliffDeg)
		h = math.max(h, 11 * fade * smooth(-0.01, 0.03, c))
		zone = ZONE_CLIFFS
	end

	-- Polar caps: thick ice over land and sea.
	local polarLatitude = math.abs(latitude)
		+ 3.5 * math.noise(p.X * 4 + 9.1, p.Y * 4 + 2.2, p.Z * 4 + 5.5)
	local polar = smooth(POLAR - 1, POLAR + 2, polarLatitude)
	if polar > 0 then
		local cap = 4 + 12 * smooth(POLAR + 2, 86, polarLatitude) + 3 * Geo.fbm(p, 8, 2, 4)
		h = lerp(h, math.max(h, cap), polar)
	end

	-- Volcano: a cone with a crater and a lava pool.
	local volcanoDeg = Geo.angle(p, Layout.VOLCANO) / DEG
	if volcanoDeg < Layout.VOLCANO_RADIUS_DEG + 1 then
		local crater = Layout.VOLCANO_CRATER_DEG
		if volcanoDeg < crater then
			h = Layout.VOLCANO_CRATER_FLOOR
				+ (Layout.VOLCANO_PEAK - Layout.VOLCANO_CRATER_FLOOR)
					* smooth(Layout.VOLCANO_LAVA_DEG, crater, volcanoDeg)
			zone = if volcanoDeg < Layout.VOLCANO_LAVA_DEG then ZONE_LAVA else ZONE_CRATER
		else
			local cone = Layout.VOLCANO_PEAK
				* (1 - smooth(crater, Layout.VOLCANO_RADIUS_DEG, volcanoDeg)) ^ 1.1
			h = math.max(h, cone)
		end
	end

	-- Valley: a round bowl with a flat floor where the robot lands.
	local valleyDeg = Geo.angle(p, Layout.VALLEY) / DEG
	if valleyDeg < Layout.VALLEY_BLEND_DEG then
		if valleyDeg < Layout.VALLEY_RADIUS_DEG then
			h = Layout.VALLEY_FLOOR
				+ (Layout.VALLEY_RIM - Layout.VALLEY_FLOOR)
					* smooth(Layout.VALLEY_INNER_DEG, Layout.VALLEY_RADIUS_DEG, valleyDeg)
		else
			h = lerp(
				Layout.VALLEY_RIM,
				h,
				smooth(Layout.VALLEY_RADIUS_DEG, Layout.VALLEY_BLEND_DEG, valleyDeg)
			)
		end
	end

	-- Village: a flat plateau.
	local villageDistance = Geo.angle(p, VILLAGE_DIR) * VILLAGE_SURFACE
	if villageDistance < Layout.VILLAGE_BLEND then
		h = lerp(
			Layout.VILLAGE_HEIGHT,
			h,
			smooth(Layout.VILLAGE_RADIUS, Layout.VILLAGE_BLEND, villageDistance)
		)
	end

	local biome: number
	if h < 0 then
		biome = OCEAN
	elseif villageDistance < Layout.VILLAGE_RADIUS then
		biome = VILLAGE
	elseif volcanoDeg < Layout.VOLCANO_RADIUS_DEG then
		biome = VOLCANO
	elseif valleyDeg < Layout.VALLEY_RADIUS_DEG then
		biome = VALLEY
	elseif polar > 0.5 then
		biome = SNOW
	elseif desert > 0.5 then
		biome = DESERT
	elseif h < 2.6 then
		biome = BEACH
	elseif mountain > 0.25 and h > 20 then
		biome = MOUNTAIN
	else
		local forest = Geo.fbm(p, 3.2, 3, 5)
			- 0.22 * (1 - smooth(70, 120, villageDistance))
			+ 0.25 * (1 - smooth(Layout.VALLEY_RADIUS_DEG, 26, valleyDeg))
		biome = if forest > 0 then FOREST else MEADOW
	end
	return h, biome, zone
end

local function bankHeight(level: number, x: number): number
	return level + 0.6 + 0.35 * x + 0.025 * x * x
end

-- Rivers and the lake: the carved height, the water level (0 = sea level)
-- and flags.
local function carve(p: Vector3, h: number): (number, number, number)
	local naturalHeight = h
	local water = 0
	local flag = 0
	for _, river in rivers do
		-- The closest piece of this river decides.
		local best = math.huge
		local bestLevel = 0
		for index, arc in river.arcs do
			if not Geo.arcFar(arc, p, river.reach) then
				local d, t = Geo.arcDistance(arc, p)
				if d < best then
					best = d
					local samples = river.levels[index]
					local f = t * (#samples - 1) + 1
					local k = math.clamp(math.floor(f), 1, #samples - 1)
					bestLevel = lerp(samples[k], samples[k + 1], f - k)
				end
			end
		end
		local distance = best * R
		local w = river.halfWidth
		if distance < w + BANK_REACH then
			if distance < w then
				local bed = bestLevel - river.depth * (1 - (distance / w) ^ 2)
				h = math.min(h, bed)
				if bestLevel > 0.05 then
					water = math.max(water, bestLevel)
					flag = FLAG_WATER
				end
			else
				local x = distance - w
				h = math.min(h, bankHeight(bestLevel, x))
				if naturalHeight > -1 and bestLevel > 0 and x < 8 then
					h = math.max(h, bestLevel + 0.7 - 0.09 * x)
				end
				if x < 3 and flag == 0 and bestLevel > 0.05 then
					flag = FLAG_BANK
				end
			end
		end
	end

	local lakeDistance = Geo.angle(p, Layout.LAKE) * R
	local lakeRadius = Layout.LAKE_RADIUS
	if lakeDistance < lakeRadius + BANK_REACH then
		if lakeDistance < lakeRadius then
			local bed = lakeLevel - Layout.LAKE_DEPTH * (1 - (lakeDistance / lakeRadius) ^ 2)
			h = math.min(h, bed)
			water = math.max(water, lakeLevel)
			flag = FLAG_WATER
		else
			local x = lakeDistance - lakeRadius
			h = math.min(h, bankHeight(lakeLevel, x))
			if x < 8 then
				h = math.max(h, lakeLevel + 0.7 - 0.09 * x)
			end
			if x < 3 and flag == 0 then
				flag = FLAG_BANK
			end
		end
	end
	return h, water, flag
end

-- Water levels of rivers follow the land a few studs below it and never go
-- back up on the way to the sea; the lake sits a little below its shore.
local function prepareWater()
	table.clear(rivers)
	for _, river in Layout.RIVERS do
		local arcs = {}
		local levels = {}
		local running = math.huge
		for index = 1, #river.points - 1 do
			local arc = Geo.arc(river.points[index], river.points[index + 1])
			local count = math.max(2, math.ceil(arc.length * R / 4))
			local samples = table.create(count + 1)
			for s = 0, count do
				local landHeight = natural(Geo.arcPoint(arc, s / count))
				running = math.min(running, math.max(landHeight - river.drop, 0))
				samples[s + 1] = running
			end
			table.insert(arcs, arc)
			table.insert(levels, samples)
		end
		table.insert(rivers, {
			arcs = arcs,
			levels = levels,
			halfWidth = river.halfWidth,
			depth = river.depth,
			reach = (river.halfWidth + BANK_REACH) / R,
		})
	end

	local lowest = math.huge
	local center = Layout.LAKE
	local side = center:Cross(Vector3.zAxis).Unit
	local ringAngle = (Layout.LAKE_RADIUS + 6) / R
	for s = 0, 23 do
		local around = CFrame.fromAxisAngle(center, s / 24 * 2 * math.pi):VectorToWorldSpace(side)
		local point = CFrame.fromAxisAngle(around, ringAngle):VectorToWorldSpace(center)
		lowest = math.min(lowest, (natural(point)))
	end
	lakeLevel = math.max(lowest - 1.5, 1.5)
end

-- Grid helpers -------------------------------------------------------------

local function faceDirection(face: number, u: number, v: number): Vector3
	if face == 0 then
		return Vector3.new(1, u, v).Unit
	elseif face == 1 then
		return Vector3.new(-1, u, v).Unit
	elseif face == 2 then
		return Vector3.new(u, 1, v).Unit
	elseif face == 3 then
		return Vector3.new(u, -1, v).Unit
	elseif face == 4 then
		return Vector3.new(u, v, 1).Unit
	end
	return Vector3.new(u, v, -1).Unit
end

-- Which cube face a direction falls on, and where on it (u, v in -1..1).
-- The terrain writer repeats this inline; keep both the same.
local function faceUV(x: number, y: number, z: number): (number, number, number)
	local ax, ay, az = math.abs(x), math.abs(y), math.abs(z)
	local face: number
	if ax >= ay and ax >= az then
		face = if x > 0 then 0 else 1
		return face, y / ax, z / ax
	elseif ay >= az then
		face = if y > 0 then 2 else 3
		return face, x / ay, z / ay
	end
	face = if z > 0 then 4 else 5
	return face, x / az, y / az
end

-- Index of the grid point at the bottom-left of the cell holding a
-- direction, plus the position inside the cell (0..1).
local function locate(direction: Vector3): (number, number, number)
	local face, u, v = faceUV(direction.X, direction.Y, direction.Z)
	local fi = (u + 1) * HALF_SPAN
	local fj = (v + 1) * HALF_SPAN
	local i0 = math.clamp(math.floor(fi), 0, N - 2)
	local j0 = math.clamp(math.floor(fj), 0, N - 2)
	return face * NN + j0 * N + i0 + 1, fi - i0, fj - j0
end

local function nearest(direction: Vector3): number
	local base, ti, tj = locate(direction)
	return base + (if ti >= 0.5 then 1 else 0) + (if tj >= 0.5 then N else 0)
end

local function pickMaterial(
	p: Vector3,
	h: number,
	biome: number,
	zone: number,
	flag: number,
	slope: number
): number
	if flag == FLAG_WATER then
		return Palette.MUD
	end
	if h < 0 then
		if h > -12 then
			return Palette.SAND
		end
		return if math.noise(p.X * 18 + 4.4, p.Y * 18 + 1.1, p.Z * 18 + 7.7) > 0.1
			then Palette.ROCK
			else Palette.SLATE
	end
	if flag == FLAG_BANK then
		return Palette.MUD
	end
	if zone == ZONE_LAVA then
		return Palette.LAVA
	elseif zone == ZONE_CRATER then
		return Palette.BASALT
	elseif zone == ZONE_CLIFFS and slope > 0.45 and biome ~= VILLAGE then
		return Palette.LIMESTONE
	end

	if biome == BEACH then
		return if slope > 1.1 then Palette.ROCK else Palette.SAND
	elseif biome == VILLAGE then
		return Palette.GRASS
	elseif biome == MEADOW then
		return if slope > 0.9 then Palette.ROCK else Palette.GRASS
	elseif biome == FOREST then
		return if slope > 0.9 then Palette.ROCK else Palette.LEAFY
	elseif biome == VALLEY then
		if slope > 1 then
			return Palette.ROCK
		end
		return if Geo.fbm(p, 14, 2, 6) > 0.18 then Palette.GRASS else Palette.LEAFY
	elseif biome == DESERT then
		if zone == ZONE_SALT then
			return Palette.SALT
		elseif zone == ZONE_MESA or slope > 0.7 then
			return Palette.SANDSTONE
		end
		return Palette.SAND
	elseif biome == MOUNTAIN then
		local snowLine = Layout.SNOW_LINE
			+ 5 * math.noise(p.X * 12 + 2.5, p.Y * 12 + 3.5, p.Z * 12 + 4.5)
		if h > snowLine then
			return if slope > 1.3 then Palette.ROCK else Palette.SNOW
		elseif slope > 0.75 then
			return if math.noise(p.X * 16 + 1.5, p.Y * 16 + 8.5, p.Z * 16 + 3.5) > 0.12
				then Palette.SLATE
				else Palette.ROCK
		elseif h < 28 then
			return Palette.GRASS
		end
		return Palette.ROCK
	elseif biome == SNOW then
		if slope > 0.8 then
			return Palette.GLACIER
		elseif h < 3 then
			return Palette.ICE
		end
		return if math.noise(p.X * 10 + 6.5, p.Y * 10 + 0.5, p.Z * 10 + 2.5) > 0.3
			then Palette.ICE
			else Palette.SNOW
	elseif biome == VOLCANO then
		return if Geo.fbm(p, 12, 2, 7) > 0.25 then Palette.ROCK else Palette.BASALT
	end
	return Palette.GRASS
end

-- Building -------------------------------------------------------------------

-- Samples the height function on the grid. `step` is called often while
-- working (the caller may yield there); pass nil to run without yielding.
local function buildGrid(step: (() -> ())?)
	prepareWater()

	local total = 6 * NN
	local zones = table.create(total, 0)
	local flags = table.create(total, 0)
	heights = table.create(total, 0)
	waterLevels = table.create(total, 0)
	biomeIds = table.create(total, OCEAN)
	materialIds = table.create(total, Palette.GRASS)

	local minHeight, maxHeight = math.huge, -math.huge
	for face = 0, 5 do
		for j = 0, N - 1 do
			local v = j / HALF_SPAN - 1
			for i = 0, N - 1 do
				local u = i / HALF_SPAN - 1
				local p = faceDirection(face, u, v)
				local naturalHeight, biome, zone = natural(p)
				local h, water, flag = carve(p, naturalHeight)
				local index = face * NN + j * N + i + 1
				heights[index] = h
				waterLevels[index] = water
				biomeIds[index] = biome
				zones[index] = zone
				flags[index] = flag
				if h < minHeight then
					minHeight = h
				end
				if h > maxHeight then
					maxHeight = h
				end
			end
			if step then
				step()
			end
		end
	end
	Heightmap.minHeight = minHeight
	Heightmap.maxHeight = maxHeight

	-- Ground materials depend on the slope, so they need the heights first.
	local du = 1 / HALF_SPAN
	for face = 0, 5 do
		local faceBase = face * NN
		for j = 0, N - 1 do
			local v = j / HALF_SPAN - 1
			local jLow, jHigh = math.max(j - 1, 0), math.min(j + 1, N - 1)
			for i = 0, N - 1 do
				local u = i / HALF_SPAN - 1
				local iLow, iHigh = math.max(i - 1, 0), math.min(i + 1, N - 1)
				local index = faceBase + j * N + i + 1
				-- Studs per unit of u and v on this face (gnomonic projection).
				local denominator = 1 + u * u + v * v
				local studsPerU = R * math.sqrt(1 + v * v) / denominator
				local studsPerV = R * math.sqrt(1 + u * u) / denominator
				local slopeU = (
					heights[faceBase + j * N + iHigh + 1] - heights[faceBase + j * N + iLow + 1]
				) / ((iHigh - iLow) * du * studsPerU)
				local slopeV = (
					heights[faceBase + jHigh * N + i + 1] - heights[faceBase + jLow * N + i + 1]
				) / ((jHigh - jLow) * du * studsPerV)
				local slope = math.sqrt(slopeU * slopeU + slopeV * slopeV)
				materialIds[index] = pickMaterial(
					faceDirection(face, u, v),
					heights[index],
					biomeIds[index],
					zones[index],
					flags[index],
					slope
				)
			end
			if step then
				step()
			end
		end
	end
	built = true
end

function Heightmap.build(step: (() -> ())?)
	if built then
		return
	end
	if building then
		-- Another thread is building it (and yields now and then): wait.
		while building do
			task.wait()
		end
		if built then
			return
		end
	end
	building = true
	local ok, problem = pcall(buildGrid, step)
	building = false
	if not ok then
		error(problem, 0)
	end
end

function Heightmap.isBuilt(): boolean
	return built
end

local function ensureBuilt()
	if not built then
		Heightmap.build(nil)
	end
end

-- The raw grid, for the terrain writer.
function Heightmap.grid(): ({ number }, { number }, { number })
	ensureBuilt()
	return heights, waterLevels, materialIds
end

-- Sampling -------------------------------------------------------------------

-- Ground height above sea level (studs) in a direction.
function Heightmap.heightAt(direction: Vector3): number
	ensureBuilt()
	local base, ti, tj = locate(direction.Unit)
	local h00, h10 = heights[base], heights[base + 1]
	local h01, h11 = heights[base + N], heights[base + N + 1]
	local low = h00 + (h10 - h00) * ti
	local high = h01 + (h11 - h01) * ti
	return low + (high - low) * tj
end

-- Water surface height above sea level: 0 for the sea, higher for rivers
-- and the lake. Water only covers ground that is lower than this.
function Heightmap.waterLevelAt(direction: Vector3): number
	ensureBuilt()
	return waterLevels[nearest(direction.Unit)]
end

-- True when the ground in this direction is under water (sea, river, lake).
function Heightmap.isWet(direction: Vector3): boolean
	ensureBuilt()
	return Heightmap.heightAt(direction) < Heightmap.waterLevelAt(direction) + 0.15
end

-- True on river and lake water (not the sea).
function Heightmap.isFreshWater(direction: Vector3): boolean
	ensureBuilt()
	local level = waterLevels[nearest(direction.Unit)]
	return level > 0.05 and Heightmap.heightAt(direction) < level
end

function Heightmap.biomeIdAt(direction: Vector3): number
	ensureBuilt()
	return biomeIds[nearest(direction.Unit)]
end

-- Biome name (see Heightmap.BIOMES) in a direction.
function Heightmap.biomeAt(direction: Vector3): string
	if direction.Magnitude < 1e-6 then
		return "ocean"
	end
	return Heightmap.BIOMES[Heightmap.biomeIdAt(direction)]
end

-- Terrain material id (see Palette) of the ground's surface.
function Heightmap.materialIdAt(direction: Vector3): number
	ensureBuilt()
	return materialIds[nearest(direction.Unit)]
end

-- How much a direction belongs to the mountain chain (0..1).
function Heightmap.mountainness(direction: Vector3): number
	local d = Geo.arcDistance(Layout.MOUNTAIN_ARC, direction.Unit)
	return 1 - smooth(0.35 * MOUNTAIN_RADIUS, MOUNTAIN_RADIUS, d)
end

-- Points along the rivers (every `spacing` studs), with the river's
-- direction there, its half width and water level. For placing things on
-- banks and riverbeds.
export type RiverPoint = {
	direction: Vector3,
	along: Vector3, -- unit tangent, downstream
	halfWidth: number,
	level: number,
	river: number,
}
function Heightmap.riverPoints(spacing: number): { RiverPoint }
	ensureBuilt()
	local points: { RiverPoint } = {}
	for riverIndex, river in rivers do
		for index, arc in river.arcs do
			local count = math.max(1, math.floor(arc.length * R / spacing))
			local samples = river.levels[index]
			for s = 0, count - 1 do
				local t = s / count
				local direction = Geo.arcPoint(arc, t)
				local ahead = Geo.arcPoint(arc, math.min(t + 0.01, 1))
				local along = ahead - direction
				along -= direction * along:Dot(direction)
				local f = t * (#samples - 1) + 1
				local k = math.clamp(math.floor(f), 1, #samples - 1)
				table.insert(points, {
					direction = direction,
					along = if along.Magnitude > 1e-9
						then along.Unit
						else direction:Cross(Vector3.xAxis).Unit,
					halfWidth = river.halfWidth,
					level = lerp(samples[k], samples[k + 1], f - k),
					river = riverIndex,
				})
			end
		end
	end
	return points
end

function Heightmap.lakeLevel(): number
	ensureBuilt()
	return lakeLevel
end

return Heightmap
