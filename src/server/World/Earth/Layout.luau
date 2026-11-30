--!strict
-- Where everything is on the Earth: continents, mountains, rivers, the
-- valley, the desert, the volcano. Latitude/longitude in degrees (see
-- Surface.directionFromLatLon: north pole at +X, village at +Y), heights in
-- studs above sea level.
--
-- The map was designed with a Python prototype of the same noise, so the
-- coasts land where this file expects them. Everything here is data;
-- Heightmap turns it into terrain.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))

local Geo = require(script.Parent:WaitForChild("Geo"))

local Layout = {}

local function dir(lat: number, lon: number): Vector3
	return Surface.directionFromLatLon(lat, lon)
end
Layout.dir = dir

local earth = GameData.bodies.earth
-- Sea level. Every height in this file is relative to it.
Layout.SEA_RADIUS = if earth then earth.radius else 240
-- Fraction of the radius taken by the glowing core (for the "dig to the
-- core" mission), from Data/bodies.json.
Layout.CORE_FRACTION = if earth then earth.core.k else 0.55

-- The village: a flat plateau around the plaza at latitude 0, longitude 0.
Layout.VILLAGE = dir(0, 0)
Layout.VILLAGE_HEIGHT = 4
Layout.VILLAGE_RADIUS = 66 -- studs of arc that are perfectly flat
Layout.VILLAGE_BLEND = 100 -- studs of arc where the plateau meets the land

-- The valley where the alien robot lands: a shallow bowl in the forest.
Layout.VALLEY = dir(15, -32)
Layout.VALLEY_FLOOR = 6 -- height of the bowl's floor
Layout.VALLEY_RIM = 15 -- height of the rim
Layout.VALLEY_INNER_DEG = 5 -- flat floor radius
Layout.VALLEY_RADIUS_DEG = 14 -- the rim (end of the "valley" biome)
Layout.VALLEY_BLEND_DEG = 21

-- The volcano: a cone with a lava crater on the western coast.
Layout.VOLCANO = dir(-25, -120)
Layout.VOLCANO_PEAK = 54
Layout.VOLCANO_CRATER_FLOOR = 40
Layout.VOLCANO_CRATER_DEG = 4.5
Layout.VOLCANO_LAVA_DEG = 1.6
Layout.VOLCANO_RADIUS_DEG = 21

-- The desert on the far side, with sandstone mesas and a salt flat.
Layout.DESERT = dir(10, 150)
Layout.DESERT_INNER_DEG = 26
Layout.DESERT_OUTER_DEG = 40
Layout.SALT_FLAT = dir(-6, 158)
Layout.SALT_FLAT_DEG = 7.5

export type Mesa = { center: Vector3, radius: number, height: number }
Layout.MESAS = {} :: { Mesa }
for _, m in { { 20, 136, 4.5, 18 }, { 2, 146, 3.5, 22 }, { 26, 158, 4, 16 }, { -10, 142, 3, 20 } } do
	table.insert(Layout.MESAS, { center = dir(m[1], m[2]), radius = m[3] * Geo.DEG, height = m[4] })
end

-- White limestone cliffs by the sea, south-east of the village.
Layout.CLIFFS = dir(-24, 34)
Layout.CLIFFS_DEG = 12

-- The polar caps start around this latitude (with noise).
Layout.POLAR_LATITUDE = 62

-- A small lake behind the university. Its water level is found from the
-- land around it.
Layout.LAKE = dir(24, 8)
Layout.LAKE_RADIUS = 20 -- studs
Layout.LAKE_DEPTH = 5

-- Land: arcs with a radius (degrees). Inside an arc is land; noise breaks
-- up the coasts. Everything else is ocean.
export type LandArc = { arc: Geo.Arc, radius: number }
Layout.LAND = {} :: { LandArc }
for _, l in
	{
		{ 8, -22, 14, 42, 30 }, -- the village's continent
		{ 34, -30, 56, 22, 22 }, -- northern forest
		{ 15, -32, 15, -32, 24 }, -- around the valley
		{ 42, 78, -36, 90, 22 }, -- the mountain chain
		{ 8, 38, 2, 80, 15 }, -- land between the village and the mountains
		{ 26, 128, -12, 166, 30 }, -- desert continent
		{ -2, -55, -20, -108, 12 }, -- peninsula to the volcano
		{ -25, -120, -25, -120, 15 }, -- volcano
		{ -40, 40, -40, 40, 6 }, -- islands
		{ -46, -28, -46, -28, 5 },
		{ 38, -150, 38, -150, 8 },
		{ -36, 128, -36, 128, 7 },
		{ 60, 100, 70, 140, 10 },
		{ -45, 165, -66, 175, 9 }, -- land bridge to the south pole
	}
do
	table.insert(Layout.LAND, {
		arc = Geo.arc(dir(l[1], l[2]), dir(l[3], l[4])),
		radius = l[5] * Geo.DEG,
	})
end

-- The mountain chain: a ridge range from north to south, east of the
-- village.
Layout.MOUNTAIN_ARC = Geo.arc(dir(40, 80), dir(-34, 92))
Layout.MOUNTAIN_RADIUS = 17 * Geo.DEG
Layout.SNOW_LINE = 40 -- mountain peaks above this height are snowy

-- Rivers run from the mountains to the sea. Their water level follows the
-- land (a few studs below it, never going back up), so the last point
-- should be out at sea.
export type River = {
	name: string,
	points: { Vector3 },
	halfWidth: number, -- studs
	depth: number, -- studs below the water
	drop: number, -- how far the water sits below the land around it
}
Layout.RIVERS = {} :: { River }
for _, r in
	{
		{
			-- Passes by the village, under the bridge.
			name = "arco_iris",
			points = {
				{ 13, 71.5 },
				{ 11, 66 },
				{ 8, 52 },
				{ 7, 40 },
				{ 5, 29 },
				{ 2, 21 },
				{ -2, 18.3 },
				{ -7, 16 },
				{ -12, 13.5 },
				{ -18, 11 },
				{ -28, 8 },
			},
			halfWidth = 6,
			depth = 4.5,
			drop = 3,
		},
		{
			name = "cascata",
			points = { { -10, 74 }, { -12, 70 }, { -15, 64 }, { -20, 58 }, { -26, 54 } },
			halfWidth = 5,
			depth = 4,
			drop = 2.5,
		},
		{
			name = "norte",
			points = { { 38.4, 69.3 }, { 40, 64 }, { 43, 57.4 }, { 45, 52 }, { 48, 46 } },
			halfWidth = 5,
			depth = 4,
			drop = 2.5,
		},
	}
do
	local points = {}
	for _, p in r.points do
		table.insert(points, dir(p[1], p[2]))
	end
	table.insert(Layout.RIVERS, {
		name = r.name,
		points = points,
		halfWidth = r.halfWidth,
		depth = r.depth,
		drop = r.drop,
	})
end

-- Places for the /lugar test command and for anyone who needs a landmark.
Layout.PLACES = {
	vila = dir(-3, 0),
	vale = Layout.VALLEY,
	lago = dir(18.5, 8),
	rio = dir(-4, 15.5),
	praia = dir(-15, -4),
	montanha = dir(4, 84),
	deserto = dir(12, 152),
	salina = Layout.SALT_FLAT,
	vulcao = dir(-21, -113),
	falesias = dir(-21, 32),
	polo_norte = dir(80, 0),
	polo_sul = dir(-80, 170),
	floresta = dir(30, -10),
} :: { [string]: Vector3 }

return Layout
