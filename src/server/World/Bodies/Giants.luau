--!strict
-- The giant planets: striped Jupiter with its Great Red Spot and a dusty,
-- mysterious haze; Saturn with its hexagon and huge rings; Uranus lying on
-- its side with thin dark rings; deep blue Neptune with its dark spot.
-- Nobody can land on a ball of gas, so each one gets a floating viewpoint
-- (Ground.Mirante) over its sunlit side.

local Build = require(script.Parent:WaitForChild("Build"))

local Giants = {}

type Band = { from: number, color: Color3 }
type Layer = { slope: number, zero: number }

-- Each band is a ball a little off-centre toward a pole: it pokes out of the
-- planet from its starting latitude up to the pole, a bit more than the band
-- before it, so the planet shows stripes. Seen from the side, the height of a
-- layer over the planet is slope * (sin(latitude) - zero).
local function addBands(body: Build.Body, pole: Vector3, bands: { Band }, slope: number): { Layer }
	local layers: { Layer } = {}
	local previous: Layer? = nil
	for index, band in bands do
		local s = math.sin(math.rad(band.from))
		local m = slope * 1.3 ^ (index - 1)
		local zero = s
		if previous then
			-- Start where the band below reaches this latitude.
			zero = s - previous.slope * (s - previous.zero) / m
		end
		local part =
			Build.ball(body.decorations, body.center + pole * m, body.radius - m * zero, band.color)
		part.Name = "Band"
		local layer = { slope = m, zero = zero }
		table.insert(layers, layer)
		previous = layer
	end
	return layers
end

-- Height of the top band over the planet at a latitude (degrees, toward the
-- pole the layers belong to).
local function heightAt(layers: { Layer }, latitude: number): number
	local s = math.sin(math.rad(latitude))
	local height = 0
	for _, layer in layers do
		height = math.max(height, layer.slope * (s - layer.zero))
	end
	return height
end

-- An oval cloud lying east-west on top of the bands.
local function cloud(
	body: Build.Body,
	layers: { Layer },
	latitude: number,
	longitude: number,
	halfLength: number,
	halfWidth: number,
	lift: number,
	color: Color3,
	material: Enum.Material?
): Part
	local direction = Build.dir(body, latitude, longitude)
	local base = body.radius + heightAt(layers, math.abs(latitude))
	return Build.oval(
		body.decorations,
		body.center,
		base,
		direction,
		Build.heading(body, direction, 90),
		halfLength,
		halfWidth,
		lift,
		color,
		material
	)
end

local function shell(
	body: Build.Body,
	radius: number,
	color: Color3,
	transparency: number,
	name: string
): Part
	local part = Build.ball(body.decorations, body.center, radius, color)
	part.Name = name
	part.Transparency = transparency
	return part
end

local function viewpoint(
	body: Build.Body,
	latitude: number,
	longitude: number,
	distance: number,
	accent: Color3
)
	local direction = Build.dir(body, latitude, longitude)
	Build.viewpoint(body, direction, distance, accent)
	body.landing = direction
end

-- Slow drifting dust and glints around a spot, for a mysterious look.
local function dust(body: Build.Body, around: Vector3, height: number, color: Color3, glint: Color3)
	local anchor = Build.anchor(body.decorations, body.center, "DustAnchor")
	for index = 1, 4 do
		local spot = Build.offset(
			body,
			around,
			body.rng:NextNumber(2, 9),
			index * 90 + body.rng:NextNumber(-30, 30)
		)
		local attachment =
			Build.attachment(anchor, body.center + spot * (body.radius + height), spot)
		Build.emitter(attachment, {
			texture = Build.SMOKE_TEXTURE,
			color = ColorSequence.new(color),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 50),
				NumberSequenceKeypoint.new(1, 100),
			}),
			transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.4, 0.82),
				NumberSequenceKeypoint.new(1, 1),
			}),
			lifetime = NumberRange.new(18, 26),
			rate = 1.5,
			speed = NumberRange.new(3, 8),
			spread = Vector2.new(90, 90),
			lightInfluence = 0.6,
			rotSpeed = NumberRange.new(-6, 6),
		})
		if index % 2 == 0 then
			Build.emitter(attachment, {
				color = ColorSequence.new(glint),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.5, 6),
					NumberSequenceKeypoint.new(1, 0),
				}),
				transparency = NumberSequence.new(0.2),
				lifetime = NumberRange.new(4, 7),
				rate = 2,
				speed = NumberRange.new(4, 10),
				spread = Vector2.new(180, 180),
				lightEmission = 1,
			})
		end
	end
end

function Giants.jupiter(body: Build.Body)
	local zone = Build.rgb(body.data.colors.surface, Color3.fromRGB(225, 190, 150))
	local belt = Build.rgb(body.data.colors.accent, Color3.fromRGB(190, 110, 80))
	local haze = Build.rgb(body.data.colors.atmosphere, Color3.fromRGB(200, 170, 140))
	local pale = Build.shade(zone, 1.25)
	local polar = Color3.fromRGB(165, 150, 140)

	Build.ball(body.decorations, body.center, body.radius, pale).Name = "Planet"
	local north = addBands(body, body.axis, {
		{ from = 7, color = belt },
		{ from = 18, color = zone },
		{ from = 24, color = Build.shade(belt, 0.9) },
		{ from = 31, color = pale },
		{ from = 40, color = Build.shade(belt, 1.2) },
		{ from = 47, color = polar },
	}, 14)
	local south = addBands(body, -body.axis, {
		{ from = 7, color = Build.shade(belt, 1.05) },
		{ from = 19, color = pale },
		{ from = 27, color = Build.shade(belt, 0.92) },
		{ from = 34, color = zone },
		{ from = 45, color = polar },
	}, 14)

	-- The Great Red Spot, a storm bigger than the Earth, and white ovals.
	local show = Build.sunLongitude(body) + 25
	cloud(body, south, -22, show, 185, 110, 4, Build.shade(zone, 1.3))
	cloud(body, south, -22, show, 160, 92, 7, Color3.fromRGB(205, 95, 65))
	cloud(body, south, -22, show, 105, 58, 9, Color3.fromRGB(180, 70, 50))
	cloud(body, south, -33, show + 30, 45, 28, 5, Color3.fromRGB(250, 245, 235))
	cloud(body, south, -34, show + 48, 38, 24, 5, Color3.fromRGB(250, 245, 235))
	cloud(body, south, -33, show - 40, 42, 26, 5, Color3.fromRGB(250, 245, 235))
	-- Dark streaks and swirls along the belts.
	for _ = 1, 8 do
		local latitude = if body.rng:NextNumber() < 0.5 then 12 else -12
		local longitude = body.rng:NextNumber(-180, 180)
		cloud(
			body,
			if latitude > 0 then north else south,
			latitude + body.rng:NextNumber(-3, 3),
			longitude,
			body.rng:NextNumber(90, 160),
			body.rng:NextNumber(10, 18),
			3,
			Build.shade(belt, 0.75)
		)
	end

	-- A dusty, mysterious haze.
	shell(body, body.radius * 1.04, haze, 0.72, "Haze")
	shell(body, body.radius * 1.1, Build.shade(haze, 1.15), 0.88, "OuterHaze")

	viewpoint(body, -20, show, body.radius * 1.6, Color3.fromRGB(255, 170, 90))
	dust(body, body.landing, body.radius * 0.5, haze, Color3.fromRGB(200, 150, 255))
	body.visualRadius = body.radius * 1.1
end

type Ring = { inner: number, outer: number, segments: number, color: Color3, transparency: number }

local SATURN_RINGS: { Ring } = {
	{
		inner = 1250,
		outer = 1480,
		segments = 56,
		color = Color3.fromRGB(125, 110, 95),
		transparency = 0.55,
	},
	{
		inner = 1480,
		outer = 1700,
		segments = 64,
		color = Color3.fromRGB(225, 205, 165),
		transparency = 0.12,
	},
	{
		inner = 1700,
		outer = 1900,
		segments = 72,
		color = Color3.fromRGB(240, 222, 180),
		transparency = 0.05,
	},
	{
		inner = 1960,
		outer = 2250,
		segments = 96,
		color = Color3.fromRGB(205, 190, 160),
		transparency = 0.22,
	},
}

function Giants.saturn(body: Build.Body)
	local zone = Build.rgb(body.data.colors.surface, Color3.fromRGB(235, 215, 160))
	local belt = Build.rgb(body.data.colors.accent, Color3.fromRGB(200, 170, 110))
	local haze = Build.rgb(body.data.colors.atmosphere, Color3.fromRGB(240, 225, 180))

	Build.ball(body.decorations, body.center, body.radius, zone).Name = "Planet"
	local north = addBands(body, body.axis, {
		{ from = 18, color = belt },
		{ from = 30, color = Build.shade(zone, 1.08) },
		{ from = 45, color = Build.shade(belt, 0.95) },
		{ from = 62, color = Color3.fromRGB(190, 180, 150) },
	}, 10)
	addBands(body, -body.axis, {
		{ from = 20, color = belt },
		{ from = 36, color = Build.shade(zone, 1.06) },
		{ from = 55, color = Build.shade(belt, 0.9) },
	}, 10)

	-- The hexagon around the north pole, and the storm in its middle.
	local hexagon = Color3.fromRGB(150, 165, 170)
	local top = heightAt(north, 80)
	for index = 0, 5 do
		local a = Build.offset(body, body.axis, 12, index * 60)
		local b = Build.offset(body, body.axis, 12, index * 60 + 60)
		local middle = (a + b).Unit
		local halfLength = (a - b).Magnitude * body.radius / 2
		Build.oval(
			body.decorations,
			body.center,
			body.radius + top,
			middle,
			b - a,
			halfLength + 8,
			12,
			2.5,
			hexagon
		)
	end
	Build.oval(
		body.decorations,
		body.center,
		body.radius + top,
		body.axis,
		body.east,
		36,
		36,
		3,
		Color3.fromRGB(120, 125, 140)
	)
	shell(body, body.radius + 30, haze, 0.85, "Haze")

	-- The rings, in the equator plane: C (dark, see-through), B (bright),
	-- the Cassini gap, then A.
	for _, ring in SATURN_RINGS do
		Build.ring(
			body.decorations,
			body.center,
			body.rotation,
			ring.inner,
			ring.outer,
			ring.segments,
			2,
			ring.color,
			nil,
			ring.transparency
		)
	end

	-- Watch from above the sunlit face of the rings.
	local side = if body.light:Dot(body.axis) >= 0 then 1 else -1
	local show = Build.sunLongitude(body) + 35
	viewpoint(body, 28 * side, show, 2900, Color3.fromRGB(255, 220, 140))
	-- A few icy pebbles from the rings float around the viewpoint.
	for _ = 1, 10 do
		local spot = Build.offset(
			body,
			body.landing,
			body.rng:NextNumber(0.6, 2),
			body.rng:NextNumber(0, 360)
		)
		local position = body.center + spot * (2900 + body.rng:NextNumber(-25, 30))
		local pebble = Build.ball(
			body.decorations,
			position,
			body.rng:NextNumber(1, 3.5),
			Color3.fromRGB(235, 240, 250),
			Enum.Material.Ice
		)
		pebble.CastShadow = true
	end
	body.visualRadius = 2250
end

function Giants.uranus(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(170, 225, 230))
	local accent = Build.rgb(body.data.colors.accent, Color3.fromRGB(140, 200, 210))

	Build.ball(body.decorations, body.center, body.radius, surface).Name = "Planet"
	addBands(body, body.axis, {
		{ from = 25, color = Build.shade(surface, 1.06) },
		{ from = 60, color = Build.shade(surface, 1.2) },
	}, 6)
	addBands(body, -body.axis, {
		{ from = 30, color = Build.shade(accent, 1.05) },
	}, 6)
	shell(body, body.radius + 14, Build.shade(surface, 1.1), 0.8, "Haze")

	-- Thin, dark rings; the outer (epsilon) ring is the brightest.
	local ringColor = Color3.fromRGB(105, 110, 118)
	Build.ring(
		body.decorations,
		body.center,
		body.rotation,
		700,
		706,
		48,
		0.6,
		ringColor,
		nil,
		0.35
	)
	Build.ring(body.decorations, body.center, body.rotation, 745, 752, 48, 0.6, ringColor, nil, 0.3)
	Build.ring(
		body.decorations,
		body.center,
		body.rotation,
		805,
		820,
		56,
		0.8,
		Color3.fromRGB(150, 155, 162),
		nil,
		0.15
	)

	local side = if body.light:Dot(body.axis) >= 0 then 1 else -1
	viewpoint(body, 30 * side, Build.sunLongitude(body) + 35, 1025, Color3.fromRGB(150, 240, 255))
	body.visualRadius = 820
end

function Giants.neptune(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(70, 110, 230))
	local dark = Build.rgb(body.data.colors.accent, Color3.fromRGB(40, 60, 150))
	local white = Color3.fromRGB(245, 248, 255)

	Build.ball(body.decorations, body.center, body.radius, surface).Name = "Planet"
	local north = addBands(body, body.axis, {
		{ from = 25, color = Build.shade(surface, 0.9) },
		{ from = 55, color = Build.shade(surface, 1.08) },
	}, 6)
	local south = addBands(body, -body.axis, {
		{ from = 18, color = Build.shade(surface, 0.88) },
		{ from = 50, color = Build.shade(surface, 1.1) },
	}, 6)

	-- The Great Dark Spot with its bright companion cloud, the small
	-- "Scooter" and long white streaks of high clouds.
	local show = Build.sunLongitude(body) + 25
	cloud(body, south, -20, show, 95, 58, 4, Build.shade(dark, 0.9))
	cloud(body, south, -26, show + 4, 40, 9, 6, white)
	cloud(body, south, -42, show - 35, 26, 14, 4, white)
	cloud(body, north, 27, show + 30, 120, 8, 4, white)
	cloud(body, north, 24, show + 75, 90, 7, 4, white)
	cloud(body, south, -55, show + 20, 50, 30, 4, Build.shade(dark, 0.85))
	shell(body, body.radius + 12, Color3.fromRGB(130, 170, 255), 0.85, "Haze")

	viewpoint(body, -14, show, body.radius * 1.6, Color3.fromRGB(120, 170, 255))
	body.visualRadius = body.radius + 12
end

return Giants
