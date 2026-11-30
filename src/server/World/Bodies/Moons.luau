--!strict
-- The moons of the giant planets and the little worlds far away: volcanic
-- Io, cracked Europa, grooved Ganymede, spotty Callisto, hazy Titan,
-- Enceladus with its geysers, Triton, Pluto with its heart and Charon.

local Build = require(script.Parent:WaitForChild("Build"))

local Moons = {}

local WHITE = Color3.fromRGB(245, 248, 255)

local function sequence(from: Color3, to: Color3): ColorSequence
	return ColorSequence.new(from, to)
end

local function growing(first: number, middle: number, last: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, first),
		NumberSequenceKeypoint.new(0.5, middle),
		NumberSequenceKeypoint.new(1, last),
	})
end

-- A spot `east` and `north` studs away from `center` on the surface.
local function near(body: Build.Body, center: Vector3, east: number, north: number): Vector3
	local distance = math.sqrt(east * east + north * north)
	if distance < 1e-3 then
		return center.Unit
	end
	return Build.offset(
		body,
		center,
		math.deg(distance / body.radius),
		math.deg(math.atan2(east, north))
	)
end

-- A patch with a darker (or lighter) middle sitting on top of it.
local function ringed(
	body: Build.Body,
	direction: Vector3,
	outer: number,
	inner: number,
	outerColor: Color3,
	innerColor: Color3,
	material: Enum.Material?
): Part
	local base = Build.patch(body, direction, outer, 0.35, outerColor, material)
	local center, radius = Build.sphereOf(base)
	return Build.capOn(
		body.ground,
		center,
		radius,
		direction,
		inner,
		0.12,
		innerColor,
		material,
		true
	)
end

function Moons.io(body: Build.Body)
	local sulfur = Build.rgb(body.data.colors.surface, Color3.fromRGB(240, 220, 80))
	local lava = Build.rgb(body.data.colors.accent, Color3.fromRGB(230, 110, 40))
	local crust = Color3.fromRGB(45, 35, 30)
	Build.surface(body, sulfur, Enum.Material.Sand)

	local pele = Build.dir(body, -18, -20)
	local loki = Build.dir(body, 13, 30)
	local prometheus = Build.dir(body, -2, 50)
	local tvashtar = Build.dir(body, 62, -10)
	local taken = { pele, loki, prometheus, tvashtar }

	-- Pele: a huge red ring of fallen sulfur around a dark volcano.
	local ring = Build.patch(body, pele, 15, 0.35, Color3.fromRGB(210, 85, 50), Enum.Material.Sand)
	local ringCenter, ringRadius = Build.sphereOf(ring)
	local inside = Build.capOn(
		body.ground,
		ringCenter,
		ringRadius,
		pele,
		11,
		0.1,
		Color3.fromRGB(235, 185, 90),
		Enum.Material.Sand,
		true
	)
	local insideCenter, insideRadius = Build.sphereOf(inside)
	Build.capOn(
		body.ground,
		insideCenter,
		insideRadius,
		pele,
		2.5,
		0.12,
		crust,
		Enum.Material.Basalt,
		true
	)

	-- Loki: a lake of lava with a glowing shore.
	local shore = Build.patch(body, loki, 7.6, 0.35, lava, Enum.Material.Neon)
	shore.Name = "LavaShore"
	local shoreCenter, shoreRadius = Build.sphereOf(shore)
	Build.capOn(
		body.ground,
		shoreCenter,
		shoreRadius,
		loki,
		6.2,
		0.12,
		crust,
		Enum.Material.Basalt,
		true
	)

	-- Orange and white plains, and dark volcanoes with orange edges.
	for index = 1, 6 do
		local color = if index % 2 == 0
			then Color3.fromRGB(235, 150, 70)
			else Build.shade(sulfur, 1.25)
		Build.patch(
			body,
			Build.freeDirection(body, taken, 16),
			body.rng:NextNumber(8, 14),
			0.25,
			color,
			Enum.Material.Sand
		)
	end
	for _ = 1, 10 do
		local size = body.rng:NextNumber(1.5, 3.2)
		ringed(
			body,
			Build.freeDirection(body, taken, 10),
			size * 1.4,
			size,
			lava,
			crust,
			Enum.Material.Basalt
		)
	end

	-- Volcano plumes shoot sulfur high into the black sky.
	local anchor = Build.anchor(body.decorations, body.center, "PlumeAnchor")
	local plumeColor = sequence(Color3.fromRGB(255, 245, 190), Color3.fromRGB(235, 170, 90))
	for _, spot in { pele, prometheus, tvashtar, loki } do
		Build.plume(body, anchor, spot, 20, 6, plumeColor, growing(2, 7, 11), 10)
	end

	body.landing = Build.litNear(body, Build.offset(body, pele, 24, 60), 0)
	Build.rocks(body, body.landing, 12, 10, 0.8, 3, Build.shade(sulfur, 0.7), Enum.Material.Basalt)
	body.visualRadius = body.radius + 34
end

function Moons.europa(body: Build.Body)
	local ice = Build.rgb(body.data.colors.surface, Color3.fromRGB(225, 235, 245))
	local crack = Build.rgb(body.data.colors.accent, Color3.fromRGB(190, 110, 90))
	Build.surface(body, ice, Enum.Material.Snow)

	-- Long reddish-brown cracks criss-cross the ice.
	for _ = 1, 10 do
		Build.line(
			body,
			body.rng:NextUnitVector(),
			body.rng:NextNumber(0, 360),
			body.rng:NextNumber(60, 140),
			body.rng:NextNumber(0.8, 1.5),
			Build.shade(crack, body.rng:NextNumber(0.85, 1.1)),
			4,
			Enum.Material.SmoothPlastic
		)
	end

	-- Chaos terrain: broken blocks of ice in brownish slush.
	local taken: { Vector3 } = {}
	for _ = 1, 3 do
		local spot = Build.freeDirection(body, taken, 25)
		Build.patch(
			body,
			spot,
			body.rng:NextNumber(6, 9),
			0.3,
			Build.shade(crack, 1.4),
			Enum.Material.Snow
		)
		Build.rocks(body, spot, 5, 6, 1.2, 2.6, ice, Enum.Material.Ice)
	end

	-- Pwyll: a young crater with bright rays.
	local pwyll = Build.dir(body, -25, 30)
	table.insert(taken, pwyll)
	Build.crater(body, pwyll, 3, Build.shade(crack, 0.9), WHITE, Enum.Material.Snow)
	Build.rays(body, pwyll, 3, 9, 30, WHITE)

	-- Land on the side that faces Jupiter.
	body.landing = Build.litNear(body, body.front, 25)
	Build.rocks(body, body.landing, 14, 10, 0.8, 2.6, ice, Enum.Material.Ice)
	body.visualRadius = body.radius + 2
end

function Moons.ganymede(body: Build.Body)
	local rock = Build.rgb(body.data.colors.surface, Color3.fromRGB(150, 140, 130))
	local bright = Build.rgb(body.data.colors.accent, Color3.fromRGB(210, 215, 225))
	Build.surface(body, rock, Enum.Material.Slate)

	-- Galileo Regio: a huge, old, dark region.
	local galileo = Build.dir(body, 35, -20)
	local taken = { galileo }
	Build.patch(body, galileo, 34, 0.3, Build.shade(rock, 0.7), Enum.Material.Slate)

	-- Lighter, younger land covered in long parallel grooves.
	for _ = 1, 4 do
		local spot = Build.freeDirection(body, taken, 32)
		local land = Build.patch(
			body,
			spot,
			body.rng:NextNumber(16, 22),
			0.35,
			Build.shade(bright, 0.95),
			Enum.Material.Slate
		)
		local center, radius = Build.sphereOf(land)
		local bearing = body.rng:NextNumber(0, 360)
		for index = -2, 2 do
			local groove = Build.offset(body, spot, index * 3, bearing + 90)
			Build.oval(
				body.decorations,
				center,
				radius,
				groove,
				Build.heading(body, groove, bearing),
				13,
				0.6,
				0.08,
				Build.shade(bright, 0.78)
			)
		end
	end

	-- Frosty poles and bright young craters.
	Build.patch(body, body.axis, 26, 0.3, Build.shade(bright, 1.15), Enum.Material.Snow)
	Build.patch(body, -body.axis, 24, 0.3, Build.shade(bright, 1.15), Enum.Material.Snow)
	table.insert(taken, body.axis)
	table.insert(taken, -body.axis)
	local osiris = Build.freeDirection(body, taken, 20)
	Build.crater(body, osiris, 3, bright, WHITE, Enum.Material.Slate)
	Build.rays(body, osiris, 3, 8, 30, bright)
	Build.craters(body, taken, 10, 2, 7, Build.shade(rock, 0.85), bright, Enum.Material.Slate)

	body.landing = Build.litNear(body, body.front, 30)
	Build.rocks(body, body.landing, 12, 10, 0.8, 3, Build.shade(rock, 1.1), Enum.Material.Slate)
	body.visualRadius = body.radius + 2
end

function Moons.callisto(body: Build.Body)
	local dark = Build.rgb(body.data.colors.surface, Color3.fromRGB(110, 100, 90))
	local bright = Build.rgb(body.data.colors.accent, Color3.fromRGB(220, 220, 220))
	Build.surface(body, dark, Enum.Material.Slate)

	-- Valhalla: a giant bullseye of rings left by an ancient impact.
	local valhalla = Build.dir(body, 15, 0)
	local taken = { valhalla }
	local rings = {
		{ 40, 0.3, Build.shade(dark, 1.3) },
		{ 32, 0.42, Build.shade(dark, 0.95) },
		{ 24, 0.56, Build.shade(dark, 1.35) },
		{ 16, 0.72, Build.shade(dark, 1.05) },
		{ 8, 0.95, Build.shade(bright, 0.95) },
	}
	for _, ring in rings do
		Build.patch(
			body,
			valhalla,
			ring[1] :: number,
			ring[2] :: number,
			ring[3] :: Color3,
			Enum.Material.Slate
		)
	end

	-- Bright little craters everywhere.
	for _ = 1, 40 do
		local spot = Build.freeDirection(body, taken, 5)
		Build.patch(
			body,
			spot,
			body.rng:NextNumber(0.6, 1.6),
			0.3,
			Build.shade(bright, body.rng:NextNumber(0.9, 1.05)),
			Enum.Material.Snow
		)
	end
	Build.craters(
		body,
		taken,
		8,
		2,
		6,
		Build.shade(dark, 0.8),
		Build.shade(dark, 1.4),
		Enum.Material.Slate
	)

	body.landing = Build.litNear(body, Build.offset(body, valhalla, 30, 180), 0)
	Build.rocks(body, body.landing, 12, 10, 0.8, 3, Build.shade(dark, 1.15), Enum.Material.Slate)
	body.visualRadius = body.radius + 2
end

local TITAN_LAKES = {
	{ 72, 20, 12 }, -- Kraken Mare
	{ 78, 140, 9 }, -- Ligeia Mare
	{ 66, -100, 7 }, -- Punga Mare
	{ 82, -40, 5 },
	{ 70, 70, 4 },
}

function Moons.titan(body: Build.Body)
	local ground = Build.rgb(body.data.colors.surface, Color3.fromRGB(190, 130, 70))
	local lakes = Build.rgb(body.data.colors.accent, Color3.fromRGB(60, 50, 40))
	local haze = Build.rgb(body.data.colors.atmosphere, Color3.fromRGB(240, 170, 80))
	Build.surface(body, ground, Enum.Material.Sand)

	-- Xanadu: a big bright land.
	local xanadu = Build.dir(body, -10, 0)
	Build.patch(body, xanadu, 28, 0.5, Build.shade(ground, 1.3), Enum.Material.Sand)

	-- Dark dunes along the equator, blown east by the wind.
	for index = 1, 14 do
		local longitude = index * 25 + body.rng:NextNumber(-8, 8)
		if longitude > 32 and longitude < 328 then
			local spot = Build.dir(body, body.rng:NextNumber(-18, 18), longitude)
			Build.oval(
				body.decorations,
				body.center,
				body.radius,
				spot,
				Build.heading(body, spot, 90),
				body.rng:NextNumber(10, 18),
				body.rng:NextNumber(2.5, 4),
				0.3,
				Build.shade(ground, 0.55),
				Enum.Material.Sand
			)
		end
	end

	-- Lakes and seas of liquid methane near the north pole.
	for _, lake in TITAN_LAKES do
		local part = Build.patch(
			body,
			Build.dir(body, lake[1], lake[2]),
			lake[3],
			0.3,
			lakes,
			Enum.Material.SmoothPlastic
		)
		part.Reflectance = 0.35
	end

	body.landing = Build.litNear(body, Build.offset(body, xanadu, 30, 0), 0)
	-- Round pebbles of ice, like river stones.
	for _ = 1, 18 do
		local spot = Build.offset(
			body,
			body.landing,
			body.rng:NextNumber(1, 10),
			body.rng:NextNumber(0, 360)
		)
		local size = body.rng:NextNumber(0.4, 1.4)
		local solid = size >= 1
		local pebble = Build.ball(
			if solid then body.ground else body.decorations,
			body.center + spot * (body.radius + size * 0.3),
			size,
			Color3.fromRGB(225, 215, 195),
			Enum.Material.SmoothPlastic,
			solid
		)
		pebble.CastShadow = true
	end

	-- A thick orange haze hides the ground when seen from space.
	local inner = Build.ball(body.decorations, body.center, body.radius + 18, haze)
	inner.Name = "Haze"
	inner.Transparency = 0.45
	local outer =
		Build.ball(body.decorations, body.center, body.radius + 30, Build.shade(haze, 1.12))
	outer.Name = "OuterHaze"
	outer.Transparency = 0.75
	body.visualRadius = body.radius + 30
end

function Moons.enceladus(body: Build.Body)
	local snow = Build.rgb(body.data.colors.surface, Color3.fromRGB(245, 250, 255))
	local blue = Build.rgb(body.data.colors.accent, Color3.fromRGB(170, 220, 255))
	Build.surface(body, snow, Enum.Material.Snow)
	local south = -body.axis

	-- "Tiger stripes": four glowing blue cracks at the south pole, each one
	-- blowing a geyser of ice into space.
	local anchor = Build.anchor(body.decorations, body.center, "GeyserAnchor")
	local halfLength = 9
	for index = 0, 3 do
		local middle = Build.offset(body, south, (index - 1.5) * 8, 0)
		local start = Build.offset(body, middle, math.deg(halfLength / body.radius), 270)
		Build.line(body, start, 90, halfLength * 2, 0.9, blue, 1, Enum.Material.Neon)
		Build.plume(body, anchor, middle, 16, 3, sequence(WHITE, blue), growing(1, 4, 8), 8)
	end

	-- Old craters, only away from the young south.
	local taken = { south }
	Build.craters(
		body,
		taken,
		8,
		1,
		3,
		Build.shade(snow, 0.9),
		WHITE,
		Enum.Material.Snow,
		function(candidate)
			return candidate:Dot(south) > 0.4
		end
	)

	body.landing = Build.litNear(body, Build.offset(body, south, 40, 0), 0)
	body.visualRadius = body.radius + 42
end

function Moons.triton(body: Build.Body)
	local ice = Build.rgb(body.data.colors.surface, Color3.fromRGB(235, 215, 215))
	local dark = Build.rgb(body.data.colors.accent, Color3.fromRGB(150, 120, 120))
	Build.surface(body, ice, Enum.Material.Snow)
	local south = -body.axis

	-- The big pink south polar cap, with dark streaks all blown the same way.
	local cap = Build.patch(body, south, 40, 0.5, Color3.fromRGB(248, 205, 205), Enum.Material.Snow)
	local capCenter, capRadius = Build.sphereOf(cap)
	local wind = body.east
	for _ = 1, 14 do
		local spot =
			Build.offset(body, south, body.rng:NextNumber(5, 36), body.rng:NextNumber(0, 360))
		Build.oval(
			body.decorations,
			capCenter,
			capRadius,
			spot,
			wind,
			body.rng:NextNumber(3, 6),
			body.rng:NextNumber(0.8, 1.4),
			0.12,
			Build.shade(dark, body.rng:NextNumber(0.8, 1))
		)
	end

	-- Dark geysers whose plumes bend in the thin wind.
	local anchor = Build.anchor(body.decorations, body.center, "GeyserAnchor")
	for index = 1, 2 do
		local spot = Build.offset(body, south, 18 + index * 6, index * 140)
		Build.plume(
			body,
			anchor,
			spot,
			10,
			2,
			sequence(Build.shade(dark, 0.6), dark),
			growing(1, 3, 6),
			6,
			wind * 1.5
		)
	end

	-- "Cantaloupe" land: lots of little round bumps in the north.
	local melon = Build.dir(body, 30, -40)
	for _ = 1, 24 do
		local spot =
			Build.offset(body, melon, body.rng:NextNumber(0, 20), body.rng:NextNumber(0, 360))
		local size = body.rng:NextNumber(1.2, 2.4)
		Build.ball(
			body.ground,
			body.center + spot * (body.radius - size * 0.45),
			size,
			Build.shade(ice, body.rng:NextNumber(0.86, 0.96)),
			Enum.Material.Snow,
			true
		)
	end
	local taken = { south, melon }
	Build.craters(
		body,
		taken,
		6,
		1.5,
		4,
		Build.shade(ice, 0.85),
		Build.shade(ice, 1.1),
		Enum.Material.Snow
	)

	body.landing = Build.litNear(body, Build.offset(body, south, 44, 90), 0)
	body.visualRadius = body.radius + 26
end

function Moons.pluto(body: Build.Body)
	local tan = Build.rgb(body.data.colors.surface, Color3.fromRGB(215, 190, 160))
	local heartColor = Build.rgb(body.data.colors.accent, Color3.fromRGB(245, 240, 235))
	Build.surface(body, tan, Enum.Material.Sand)

	-- The famous heart: a smooth plain of nitrogen ice on the left (Sputnik
	-- Planitia) and a smaller lobe on the right, ending in a point.
	local heart = Build.dir(body, 10, 0)
	local shapes = {
		{ -6.5, 4.5, 9, heartColor },
		{ 6.5, 4.5, 8.5, Build.shade(heartColor, 0.93) },
		{ 0, -3, 8.5, heartColor },
		{ 0, -9, 6, heartColor },
		{ 0, -14, 3.5, heartColor },
		{ 0, -17.5, 1.6, heartColor },
	}
	local taken: { Vector3 } = {}
	for _, shape in shapes do
		local spot = near(body, heart, shape[1] :: number, shape[2] :: number)
		Build.patch(body, spot, shape[3] :: number, 0.35, shape[4] :: Color3, Enum.Material.Snow)
		table.insert(taken, spot)
	end

	-- Icy mountains along the heart's west edge.
	for index = 1, 6 do
		local spot = near(body, heart, -15.5 + body.rng:NextNumber(-1.5, 1.5), -9 + index * 2.6)
		Build.patch(
			body,
			spot,
			body.rng:NextNumber(2, 3),
			body.rng:NextNumber(1.5, 3),
			Build.shade(heartColor, 0.88),
			Enum.Material.Snow
		)
	end

	-- Cthulhu: a long, dark red-brown land near the equator.
	local cthulhu = Build.dir(body, -5, -55)
	table.insert(taken, cthulhu)
	Build.oval(
		body.decorations,
		body.center,
		body.radius,
		cthulhu,
		Build.heading(body, cthulhu, 90),
		26,
		9,
		0.25,
		Color3.fromRGB(110, 60, 45),
		Enum.Material.Sand
	)
	Build.craters(
		body,
		taken,
		8,
		1.2,
		3.5,
		Build.shade(tan, 0.8),
		Build.shade(tan, 1.15),
		Enum.Material.Sand
	)

	body.landing = Build.litNear(body, near(body, heart, 14, -6), 0)
	Build.rocks(body, body.landing, 10, 10, 0.8, 2.4, Build.shade(tan, 0.95), Enum.Material.Sand)
	body.visualRadius = body.radius + 3
end

function Moons.charon(body: Build.Body)
	local gray = Build.rgb(body.data.colors.surface, Color3.fromRGB(150, 145, 140))
	local red = Build.rgb(body.data.colors.accent, Color3.fromRGB(130, 60, 50))
	Build.surface(body, gray, Enum.Material.Slate)

	-- Mordor Macula: the reddish north pole.
	ringed(body, body.axis, 11, 6, red, Build.shade(red, 0.8), Enum.Material.Sand)

	-- Serenity Chasma: a long canyon along the equator.
	Build.line(
		body,
		Build.dir(body, -2, -60),
		95,
		45,
		1.6,
		Build.shade(gray, 0.55),
		3,
		Enum.Material.Slate
	)
	local taken = { body.axis }
	Build.craters(
		body,
		taken,
		8,
		0.8,
		2.5,
		Build.shade(gray, 0.8),
		Build.shade(gray, 1.2),
		Enum.Material.Slate
	)

	-- Land on the side that faces Pluto.
	body.landing = Build.litNear(body, Build.dir(body, 35, 0), 0)
	Build.rocks(body, body.landing, 8, 10, 0.8, 2.2, Build.shade(gray, 1.05), Enum.Material.Slate)
	body.visualRadius = body.radius + 1
end

return Moons
