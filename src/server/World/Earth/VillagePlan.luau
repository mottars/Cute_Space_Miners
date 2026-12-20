--!strict
-- The village's plan: where the plaza, buildings, houses and paths are.
--
-- Plan coordinates are studs on a flat map around the fountain: x to the
-- east, y to the north. The village sits at latitude 0, longitude 0 (world
-- +Y from the Earth's centre), so north is +X and east is +Z there. Both
-- the terrain (paved paths) and the village builder read this file.

local Layout = require(script.Parent:WaitForChild("Layout"))
local Palette = require(script.Parent:WaitForChild("Palette"))

local VillagePlan = {}

-- Radius of the plateau's surface from the Earth's centre.
VillagePlan.SURFACE_RADIUS = Layout.SEA_RADIUS + Layout.VILLAGE_HEIGHT
local VR = VillagePlan.SURFACE_RADIUS

-- Plan coordinates to a direction from the Earth's centre.
function VillagePlan.direction(x: number, y: number): Vector3
	return Vector3.new(y, VR, x).Unit
end

function VillagePlan.directionOf(at: Vector2): Vector3
	return Vector3.new(at.Y, VR, at.X).Unit
end

-- A direction from the Earth's centre to plan coordinates (only meaningful
-- on the village's side of the Earth).
function VillagePlan.toPlan(direction: Vector3): Vector2
	if direction.Y <= 1e-3 then
		return Vector2.new(math.huge, math.huge)
	end
	return Vector2.new(direction.Z / direction.Y * VR, direction.X / direction.Y * VR)
end

-- A point at a bearing (degrees clockwise from north) and distance.
local function polar(bearing: number, distance: number): Vector2
	local b = math.rad(bearing)
	return Vector2.new(math.sin(b) * distance, math.cos(b) * distance)
end
VillagePlan.polar = polar

export type Building = {
	kind: string, -- "universidade" | "biblioteca" | "oficina" | "escola" | "casa"
	at: Vector2, -- centre of the footprint
	width: number, -- along the front
	depth: number, -- front to back
}

VillagePlan.PLAZA_RADIUS = 20
VillagePlan.FOUNTAIN = Vector2.zero
VillagePlan.SPAWN = Vector2.new(0, -12)
VillagePlan.CHILD = Vector2.new(-8, -9) -- where the child plays

-- Every building faces the fountain.
VillagePlan.BUILDINGS = {
	{ kind = "universidade", at = Vector2.new(0, 52), width = 40, depth = 34 },
	-- The players' house, where workstations are built: on the plaza, beside
	-- the university, in sight of the spawn point.
	{ kind = "casa", at = polar(55, 46), width = 22, depth = 18 },
	{ kind = "oficina", at = polar(128, 42), width = 20, depth = 16 },
	{ kind = "escola", at = polar(232, 44), width = 26, depth = 20 },
	{ kind = "biblioteca", at = polar(34, 74), width = 26, depth = 22 },
} :: { Building }

VillagePlan.HOUSE_SIZE = 12
VillagePlan.HOUSES = {
	polar(160, 52),
	polar(200, 52),
	polar(270, 50),
	polar(322, 50),
	polar(104, 60),
	polar(64, 72),
	polar(120, 72),
	polar(168, 72),
	polar(192, 72),
	polar(272, 72),
	polar(312, 72),
	polar(0, 88),
	polar(136, 80),
} :: { Vector2 }

-- Where the forest ranger waits, at the edge of the forest on the way to
-- the valley.
VillagePlan.RANGER = polar(295, 76)

-- Fruit trees (fruta-estrela) around the village.
VillagePlan.FRUIT_TREES = {
	polar(250, 74),
	polar(232, 78),
	polar(210, 72),
	polar(332, 76),
	polar(350, 80),
	polar(12, 78),
	polar(145, 70),
	polar(78, 72),
} :: { Vector2 }

-- Unit vector pointing from a building toward the fountain.
function VillagePlan.facing(at: Vector2): Vector2
	if at.Magnitude < 1e-3 then
		return Vector2.new(0, 1)
	end
	return -at.Unit
end

-- The middle of a building's front wall (its doorway).
function VillagePlan.doorOf(at: Vector2, depth: number): Vector2
	return at + VillagePlan.facing(at) * (depth / 2)
end

export type Path = {
	a: Vector2,
	b: Vector2,
	halfWidth: number,
}

local paths: { Path } = {}
VillagePlan.PATHS = paths

local function addPath(a: Vector2, b: Vector2, width: number)
	table.insert(paths, { a = a, b = b, halfWidth = width / 2 })
end

local function planOfLatLon(lat: number, lon: number): Vector2
	return VillagePlan.toPlan(Layout.dir(lat, lon))
end

-- The three main paths: east over the bridge toward the mountains, south to
-- the beach, north-west through the forest to the valley.
VillagePlan.EAST_PATH_END = planOfLatLon(0.8, 31)
VillagePlan.SOUTH_PATH_END = planOfLatLon(-17.5, 0)
VillagePlan.VALLEY_PATH_END = planOfLatLon(11, -24)
addPath(polar(90, 17), VillagePlan.EAST_PATH_END, 7)
addPath(polar(180, 17), VillagePlan.SOUTH_PATH_END, 7)
addPath(polar(295, 17), VillagePlan.VALLEY_PATH_END, 7)

-- A path from the plaza to every door.
for _, building in VillagePlan.BUILDINGS do
	local door = VillagePlan.doorOf(building.at, building.depth)
	addPath(door.Unit * 17, door - VillagePlan.facing(building.at) * 2, 6)
end
for _, house in VillagePlan.HOUSES do
	local door = VillagePlan.doorOf(house, VillagePlan.HOUSE_SIZE)
	addPath(door.Unit * 17, door, 4)
end

-- Paved ground under the buildings (so grass does not poke through floors).
export type Zone = { at: Vector2, radius: number }
local zones: { Zone } = {}
VillagePlan.PAVED = zones
for _, building in VillagePlan.BUILDINGS do
	table.insert(zones, {
		at = building.at,
		radius = math.sqrt(building.width ^ 2 + building.depth ^ 2) / 2 + 1,
	})
end
for _, house in VillagePlan.HOUSES do
	table.insert(zones, { at = house, radius = VillagePlan.HOUSE_SIZE * 0.75 })
end

local function segmentDistance(p: Vector2, a: Vector2, b: Vector2): number
	local ab = b - a
	local lengthSquared = ab:Dot(ab)
	local t = if lengthSquared > 1e-9 then math.clamp((p - a):Dot(ab) / lengthSquared, 0, 1) else 0
	return (p - (a + ab * t)).Magnitude
end
VillagePlan.segmentDistance = segmentDistance

local REACH = 175 -- nothing of the village's paving is farther than this

-- Terrain material for the ground at a direction: the plaza, paths and the
-- ground under buildings. nil when the village does not pave it.
function VillagePlan.materialAt(direction: Vector3): number?
	if direction.Y < 0.5 then
		return nil
	end
	local p = VillagePlan.toPlan(direction)
	local distance = p.Magnitude
	if distance > REACH then
		return nil
	end
	if distance <= VillagePlan.PLAZA_RADIUS then
		return Palette.PAVEMENT
	end
	for _, zone in zones do
		if (p - zone.at).Magnitude <= zone.radius then
			return Palette.COBBLE
		end
	end
	for _, path in paths do
		if segmentDistance(p, path.a, path.b) <= path.halfWidth then
			return if distance <= Layout.VILLAGE_RADIUS then Palette.COBBLE else Palette.GROUND
		end
	end
	return nil
end

-- Distance (studs) from a plan point to the nearest path's edge (negative
-- inside a path).
function VillagePlan.pathClearance(p: Vector2): number
	local best = math.huge
	for _, path in paths do
		best = math.min(best, segmentDistance(p, path.a, path.b) - path.halfWidth)
	end
	return best
end

return VillagePlan
