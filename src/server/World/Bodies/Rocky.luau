--!strict
-- The rocky inner worlds: Mercury, Venus, the Moon, Mars with Phobos and
-- Deimos, Ceres and the metal asteroid Psyche.

local Build = require(script.Parent:WaitForChild("Build"))

local Rocky = {}

local WHITE = Color3.fromRGB(245, 245, 250)

-- An extra lobe that makes a body lumpy like a potato. Returns its centre.
local function lobe(
	body: Build.Body,
	offset: Vector3,
	radius: number,
	color: Color3,
	material: Enum.Material
): Vector3
	local center = body.center + offset
	local part = Build.ball(body.ground, center, radius, color, material, true)
	part.CastShadow = true
	return center
end

function Rocky.mercury(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(120, 115, 110))
	local dark = Build.rgb(body.data.colors.accent, Color3.fromRGB(70, 65, 65))
	local rim = Build.shade(surface, 1.18)
	Build.surface(body, Color3.fromRGB(120, 115, 110), Enum.Material.Concrete)
	local taken: { Vector3 } = {}

	-- Caloris: a giant basin with rings.
	local caloris = Build.dir(body, 30, 0)
	table.insert(taken, caloris)
	Build.patch(body, caloris, 34, 0.3, Build.shade(surface, 0.85), Enum.Material.Concrete)
	Build.patch(body, caloris, 27, 0.4, Build.shade(surface, 1.12), Enum.Material.Concrete)
	Build.patch(body, caloris, 19, 0.5, Build.shade(surface, 0.95), Enum.Material.Concrete)

	-- Hokusai: a young crater with long bright rays.
	local hokusai = Build.dir(body, 57, 70)
	table.insert(taken, hokusai)
	Build.crater(
		body,
		hokusai,
		4,
		Build.shade(surface, 1.1),
		Build.shade(surface, 1.35),
		Enum.Material.Concrete
	)
	Build.rays(body, hokusai, 4, 9, 34, Build.shade(surface, 1.4))

	-- Ice hides in the shadow of craters at both poles.
	for _, pole in { body.axis, -body.axis } do
		for index = 1, 3 do
			local spot = Build.offset(body, pole, if index == 1 then 2 else 9, index * 120)
			table.insert(taken, spot)
			Build.crater(body, spot, body.rng:NextNumber(3, 4.5), WHITE, rim, Enum.Material.Snow)
		end
	end

	for _ = 1, 4 do
		Build.patch(
			body,
			Build.freeDirection(body, taken, 15),
			body.rng:NextNumber(12, 20),
			0.2,
			dark
		)
	end
	Build.craters(body, taken, 26, 2, 11, Build.shade(surface, 0.78), rim, Enum.Material.Concrete)

	body.landing = Build.litNear(body, caloris, 22)
	Build.rocks(body, body.landing, 14, 14, 0.8, 3, surface, Enum.Material.Slate)
	body.visualRadius = body.radius + 2
end

function Rocky.venus(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(200, 150, 80))
	local clouds = Build.rgb(body.data.colors.atmosphere, Color3.fromRGB(250, 220, 140))
	Build.surface(body, Color3.fromRGB(200, 150, 80), Enum.Material.Basalt)
	local taken: { Vector3 } = {}

	-- Maat Mons, a huge shield volcano with dark lava flows.
	local maat = Build.dir(body, 5, 0)
	table.insert(taken, maat)
	local mountain =
		Build.patch(body, maat, 30, 8, Build.shade(surface, 0.92), Enum.Material.Basalt)
	local capCenter, capRadius = Build.sphereOf(mountain)
	local peak = Build.capOn(
		body.ground,
		capCenter,
		capRadius,
		maat,
		9,
		2.5,
		Build.shade(surface, 0.8),
		Enum.Material.Basalt,
		true
	)
	local peakCenter, peakRadius = Build.sphereOf(peak)
	Build.capOn(
		body.ground,
		peakCenter,
		peakRadius,
		maat,
		3,
		0.3,
		Color3.fromRGB(90, 50, 30),
		Enum.Material.Basalt,
		true
	)
	for index = 1, 6 do
		local bearing = index * 60 + body.rng:NextNumber(-15, 15)
		local flow = Build.offset(body, maat, 7, bearing)
		Build.oval(
			body.decorations,
			body.center,
			body.radius + 1,
			flow,
			Build.heading(body, flow, bearing),
			body.rng:NextNumber(10, 16),
			3,
			0.4,
			Color3.fromRGB(140, 80, 45)
		)
	end

	-- "Pancake" domes, coronae rings and dark lava plains.
	for _ = 1, 7 do
		Build.patch(
			body,
			Build.freeDirection(body, taken, 10),
			body.rng:NextNumber(5, 8),
			1.6,
			Build.shade(surface, 1.12)
		)
	end
	for _ = 1, 3 do
		local corona = Build.freeDirection(body, taken, 14)
		Build.patch(body, corona, 16, 0.6, Build.shade(surface, 1.15), Enum.Material.Basalt)
		Build.patch(body, corona, 12, 0.75, Build.shade(surface, 0.88), Enum.Material.Basalt)
	end
	for _ = 1, 6 do
		Build.patch(
			body,
			Build.freeDirection(body, taken, 12),
			body.rng:NextNumber(14, 26),
			0.2,
			Build.shade(surface, 0.8)
		)
	end

	body.landing = Build.litNear(body, maat, 14)
	Build.rocks(
		body,
		body.landing,
		22,
		12,
		0.8,
		3.5,
		Build.shade(surface, 0.75),
		Enum.Material.Basalt
	)

	-- Thick sulfuric clouds hide the ground when seen from space.
	local inner = Build.ball(
		body.decorations,
		body.center,
		body.radius + 34,
		Build.shade(clouds, 0.95),
		Enum.Material.SmoothPlastic
	)
	inner.Name = "Clouds"
	inner.Transparency = 0.3
	local outer = Build.ball(
		body.decorations,
		body.center,
		body.radius + 46,
		Build.shade(clouds, 1.1),
		Enum.Material.SmoothPlastic
	)
	outer.Name = "CloudTops"
	outer.Transparency = 0.6
	body.visualRadius = body.radius + 46
end

-- The Moon. The side facing the Earth (Front) has the real dark maria and
-- the famous craters, at their real latitudes and longitudes.
local MARIA = {
	{ 33, -16, 19 }, -- Imbrium
	{ 28, 17, 11 }, -- Serenitatis
	{ 8, 30, 13 }, -- Tranquillitatis
	{ 17, 59, 8 }, -- Crisium
	{ -8, 51, 10 }, -- Fecunditatis
	{ -15, 35, 6 }, -- Nectaris
	{ -21, -17, 11 }, -- Nubium
	{ -24, -39, 7 }, -- Humorum
	{ 18, -57, 20 }, -- Oceanus Procellarum
	{ 2, -45, 15 },
	{ 34, -52, 12 },
}

function Rocky.moon(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(200, 200, 195))
	local maria = Build.rgb(body.data.colors.accent, Color3.fromRGB(110, 110, 115))
	local rim = Build.shade(surface, 1.1)
	local floor = Build.shade(surface, 0.8)
	Build.surface(body, Color3.fromRGB(200, 200, 195), Enum.Material.Concrete)

	local taken: { Vector3 } = {}
	for _, mare in MARIA do
		local direction = Build.dir(body, mare[1], mare[2])
		Build.patch(
			body,
			direction,
			mare[3],
			0.3,
			Build.shade(maria, body.rng:NextNumber(0.92, 1.06)),
			Enum.Material.Concrete
		)
		table.insert(taken, direction)
	end
	-- Mare Frigoris: a long thin band in the north.
	Build.oval(
		body.decorations,
		body.center,
		body.radius,
		Build.dir(body, 56, 0),
		body.east,
		24,
		4.5,
		0.32,
		maria,
		Enum.Material.Concrete
	)

	-- Famous craters.
	local tycho = Build.dir(body, -43, -11)
	Build.crater(
		body,
		tycho,
		4.5,
		Build.shade(surface, 1.05),
		Build.shade(surface, 1.25),
		Enum.Material.Concrete
	)
	Build.rays(body, tycho, 4.5, 10, 50, Build.shade(surface, 1.3))
	local copernicus = Build.dir(body, 10, -20)
	Build.crater(body, copernicus, 5, floor, rim, Enum.Material.Concrete)
	Build.rays(body, copernicus, 5, 7, 24, Build.shade(surface, 1.22))
	Build.crater(
		body,
		Build.dir(body, 8, -38),
		2.5,
		floor,
		Build.shade(surface, 1.3),
		Enum.Material.Concrete
	) -- Kepler
	Build.crater(
		body,
		Build.dir(body, 24, -47),
		2.5,
		WHITE,
		Build.shade(surface, 1.3),
		Enum.Material.Concrete
	) -- Aristarchus
	Build.crater(
		body,
		Build.dir(body, 51, -9),
		5,
		Build.shade(maria, 0.9),
		rim,
		Enum.Material.Concrete
	) -- Plato
	Build.crater(body, Build.dir(body, -58, -14), 8, floor, rim, Enum.Material.Concrete) -- Clavius
	Build.crater(body, Build.dir(body, -11, 26), 5, floor, rim, Enum.Material.Concrete) -- Theophilus
	for _, direction in { tycho, copernicus } do
		table.insert(taken, direction)
	end

	-- The far side: no big maria, many more craters, and the huge South
	-- Pole-Aitken basin.
	Build.patch(
		body,
		Build.dir(body, -55, 180),
		32,
		0.25,
		Build.shade(surface, 0.88),
		Enum.Material.Concrete
	)
	Build.craters(body, taken, 30, 1.5, 9, floor, rim, Enum.Material.Concrete)

	-- Land near the line between day and night on the near side, with the
	-- Earth and the Sun both in the sky.
	local towardEarth = body.front
	if body.parentCenter then
		towardEarth = (body.parentCenter - body.center).Unit
	end
	body.landing = Build.litNear(body, towardEarth, 50)
	Build.rocks(
		body,
		body.landing,
		26,
		12,
		0.7,
		3.2,
		Build.shade(surface, 0.9),
		Enum.Material.Slate
	)
	body.visualRadius = body.radius + 2
end

function Rocky.mars(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(200, 95, 60))
	local ice = Build.rgb(body.data.colors.accent, Color3.fromRGB(240, 235, 235))
	local dust = Build.rgb(body.data.colors.atmosphere, Color3.fromRGB(230, 170, 130))
	Build.surface(body, Color3.fromRGB(200, 95, 60), Enum.Material.Sand)
	local taken: { Vector3 } = {}

	-- White polar caps of water and dry ice.
	Build.patch(body, body.axis, 36, 1.2, ice, Enum.Material.Snow)
	Build.patch(body, body.axis, 22, 1.8, WHITE, Enum.Material.Snow)
	Build.patch(body, -body.axis, 26, 1.2, ice, Enum.Material.Snow)
	table.insert(taken, body.axis)
	table.insert(taken, -body.axis)

	-- Olympus Mons: the biggest volcano in the Solar System, a wide shield
	-- with a cliff around it and a caldera on top.
	local olympus = Build.dir(body, 18, -28)
	table.insert(taken, olympus)
	local volcano = Build.shade(surface, 1.08)
	Build.patch(body, olympus, 40, 3, Build.shade(surface, 0.9), Enum.Material.Sand)
	local shield = Build.patch(body, olympus, 30, 11, volcano, Enum.Material.Rock)
	local summit, summitRadius = Build.sphereOf(shield)
	local caldera = Build.capOn(
		body.ground,
		summit,
		summitRadius,
		olympus,
		7,
		0.3,
		Build.shade(surface, 0.7),
		Enum.Material.Rock,
		true
	)
	local inner, innerRadius = Build.sphereOf(caldera)
	Build.capOn(
		body.ground,
		inner,
		innerRadius,
		olympus,
		4,
		0.15,
		Build.shade(surface, 0.55),
		Enum.Material.Rock,
		true
	)

	-- The three Tharsis volcanoes in a row.
	for index, spot in { { -9, 0 }, { 1, 4 }, { 11, 8 } } do
		local direction = Build.dir(body, spot[1], spot[2])
		table.insert(taken, direction)
		local cone =
			Build.patch(body, direction, 12, 4.5 + index * 0.5, volcano, Enum.Material.Rock)
		local top, topRadius = Build.sphereOf(cone)
		Build.capOn(
			body.ground,
			top,
			topRadius,
			direction,
			2.5,
			0.3,
			Build.shade(surface, 0.6),
			Enum.Material.Rock,
			true
		)
	end

	-- Valles Marineris: a long dark canyon east of Tharsis, with pale walls.
	local start = Build.dir(body, -8, 14)
	local canyon = Color3.fromRGB(115, 45, 30)
	for index = 0, 6 do
		local spot = Build.offset(body, start, index * 6.5, 95)
		local along = Build.heading(body, spot, 95)
		Build.oval(
			body.decorations,
			body.center,
			body.radius,
			spot,
			along,
			8,
			2.6 - index * 0.15,
			0.3,
			canyon,
			Enum.Material.Rock
		)
		local side = along:Cross(spot.Unit)
		for _, sign in { -1, 1 } do
			local wall = (spot * body.radius + side * (sign * 3.4)).Unit
			Build.oval(
				body.decorations,
				body.center,
				body.radius,
				wall,
				along,
				7.5,
				0.9,
				0.45,
				Build.shade(surface, 1.15),
				Enum.Material.Rock
			)
		end
	end

	-- Dark plains (like Syrtis Major) and craters, Hellas the biggest.
	for _ = 1, 4 do
		Build.patch(
			body,
			Build.freeDirection(body, taken, 18),
			body.rng:NextNumber(14, 24),
			0.25,
			Build.shade(surface, 0.72)
		)
	end
	local hellas = Build.dir(body, -42, 160)
	table.insert(taken, hellas)
	Build.patch(body, hellas, 24, 0.3, Build.shade(surface, 1.12), Enum.Material.Sand)
	Build.craters(
		body,
		taken,
		14,
		2,
		7,
		Build.shade(surface, 0.8),
		Build.shade(surface, 1.12),
		Enum.Material.Sand
	)

	body.landing = Build.litNear(body, Build.offset(body, olympus, 14, 110), 0)
	Build.rocks(
		body,
		body.landing,
		24,
		14,
		0.8,
		3.4,
		Build.shade(surface, 0.85),
		Enum.Material.Rock
	)

	-- Red dust: drifting haze near the ground and two little dust devils.
	local anchor = Build.anchor(body.decorations, body.center, "DustAnchor")
	local dustColor = ColorSequence.new(dust, Build.shade(surface, 1.05))
	for index = 1, 6 do
		local spot = if index <= 2
			then Build.offset(body, body.landing, 5 + index * 4, index * 140)
			else body.rng:NextUnitVector()
		local devil = index <= 2
		local attachment = Build.attachment(anchor, body.center + spot * (body.radius + 0.5), spot)
		Build.emitter(attachment, {
			texture = Build.SMOKE_TEXTURE,
			color = dustColor,
			size = if devil
				then NumberSequence.new(1.5, 5)
				else NumberSequence.new({
					NumberSequenceKeypoint.new(0, 8),
					NumberSequenceKeypoint.new(1, 20),
				}),
			transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, if devil then 0.45 else 0.75),
				NumberSequenceKeypoint.new(1, 1),
			}),
			lifetime = if devil then NumberRange.new(2.5, 3.5) else NumberRange.new(10, 16),
			rate = if devil then 18 else 2,
			speed = if devil then NumberRange.new(7, 10) else NumberRange.new(1, 3),
			spread = if devil then Vector2.new(6, 6) else Vector2.new(80, 80),
			lightInfluence = 1,
			rotSpeed = if devil then NumberRange.new(200, 320) else NumberRange.new(-10, 10),
		})
	end
	body.visualRadius = body.radius + 12
end

function Rocky.phobos(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(110, 100, 95))
	local dark = Build.rgb(body.data.colors.accent, Color3.fromRGB(80, 75, 70))
	Build.surface(body, Color3.fromRGB(110, 100, 95), Enum.Material.Slate)
	-- A potato: two more lobes along the line toward Mars.
	local head = lobe(body, body.front * 13, 15, surface, Enum.Material.Slate)
	lobe(
		body,
		-body.front * 11 + body.axis * 3,
		14,
		Build.shade(surface, 0.96),
		Enum.Material.Slate
	)

	-- Stickney, the giant crater at one end.
	local stickney = (body.front + body.east * 0.5).Unit
	Build.capOn(body.ground, head, 15, stickney, 8, 0.4, dark, Enum.Material.Slate, true)
	Build.capOn(
		body.ground,
		head,
		15,
		stickney,
		10,
		0.25,
		Build.shade(surface, 1.15),
		Enum.Material.Slate,
		true
	)

	-- Long parallel grooves.
	for index = -2, 2 do
		local start = Build.offset(body, -body.east, index * 4, 0)
		Build.line(body, start, 90, 26, 0.7, dark, 2, Enum.Material.Slate)
	end
	local taken = { stickney }
	Build.craters(body, taken, 6, 1.2, 3, dark, Build.shade(surface, 1.1), Enum.Material.Slate)
	body.landing = Build.litNear(body, body.axis, 50)
	body.visualRadius = 28
end

function Rocky.deimos(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(150, 135, 120))
	local dark = Build.rgb(body.data.colors.accent, Color3.fromRGB(110, 100, 90))
	Build.surface(body, Color3.fromRGB(150, 135, 120), Enum.Material.Sand)
	lobe(body, body.front * 6, 11, surface, Enum.Material.Sand)
	lobe(body, -body.front * 5 + body.axis * 3, 10, Build.shade(surface, 1.04), Enum.Material.Sand)
	local taken: { Vector3 } = {}
	Build.craters(body, taken, 4, 1, 2.5, dark, Build.shade(surface, 1.1), Enum.Material.Sand)
	-- Smooth dust that fills the craters makes bright patches.
	for _ = 1, 3 do
		Build.patch(
			body,
			Build.freeDirection(body, taken, 20),
			body.rng:NextNumber(3, 5),
			0.25,
			Build.shade(surface, 1.2)
		)
	end
	body.landing = Build.litNear(body, body.axis, 50)
	body.visualRadius = 19
end

function Rocky.ceres(body: Build.Body)
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(95, 95, 100))
	local bright = Build.rgb(body.data.colors.accent, Color3.fromRGB(250, 250, 255))
	Build.surface(body, Color3.fromRGB(95, 95, 100), Enum.Material.Slate)
	local taken: { Vector3 } = {}

	-- Occator crater and its bright salt spots.
	local occator = Build.dir(body, 20, 0)
	table.insert(taken, occator)
	local floor = Build.crater(
		body,
		occator,
		7.5,
		Build.shade(surface, 0.85),
		Build.shade(surface, 1.25),
		Enum.Material.Slate
	)
	local floorCenter, floorRadius = Build.sphereOf(floor)
	-- Cerealia, the bright dome in the middle, and the Vinalia spots.
	local dome = Build.capOn(
		body.ground,
		floorCenter,
		floorRadius,
		occator,
		2.6,
		0.5,
		bright,
		Enum.Material.SmoothPlastic,
		true
	)
	local domeCenter, domeRadius = Build.sphereOf(dome)
	Build.capOn(
		body.decorations,
		domeCenter,
		domeRadius,
		occator,
		1.6,
		0.1,
		bright,
		Enum.Material.Neon
	)
	for index = 1, 3 do
		local spot = Build.offset(body, occator, 3.6 + index * 0.7, 60 + index * 25)
		Build.capOn(
			body.decorations,
			floorCenter,
			floorRadius,
			spot,
			body.rng:NextNumber(0.7, 1.1),
			0.12,
			bright,
			Enum.Material.Neon
		)
	end

	-- Ahuna Mons: a lonely icy mountain with bright streaks.
	local ahuna = Build.dir(body, -10, -35)
	table.insert(taken, ahuna)
	Build.patch(body, ahuna, 6, 4, Build.shade(surface, 1.15), Enum.Material.Slate)
	for index = 1, 4 do
		local streak = Build.offset(body, ahuna, 4, index * 90)
		Build.oval(
			body.decorations,
			body.center,
			body.radius + 1.5,
			streak,
			Build.heading(body, streak, index * 90),
			2.2,
			0.5,
			0.6,
			bright
		)
	end

	Build.craters(
		body,
		taken,
		12,
		1.5,
		6,
		Build.shade(surface, 0.8),
		Build.shade(surface, 1.2),
		Enum.Material.Slate
	)
	body.landing = Build.litNear(body, Build.offset(body, occator, 14, 200), 0)
	Build.rocks(
		body,
		body.landing,
		10,
		10,
		0.8,
		2.5,
		Build.shade(surface, 1.1),
		Enum.Material.Slate
	)
	body.visualRadius = body.radius + 2
end

function Rocky.psyche(body: Build.Body)
	local metal = Build.rgb(body.data.colors.surface, Color3.fromRGB(170, 165, 155))
	local shine = Build.rgb(body.data.colors.accent, Color3.fromRGB(220, 220, 235))
	local main = Build.surface(body, Color3.fromRGB(170, 165, 155), Enum.Material.Metal)
	main.Reflectance = 0.15
	lobe(body, body.front * 16, 26, metal, Enum.Material.Metal)
	lobe(body, -body.front * 14 + body.east * 6, 24, Build.shade(metal, 0.95), Enum.Material.Metal)

	local taken: { Vector3 } = {}
	for _ = 1, 6 do
		local plate = Build.patch(
			body,
			Build.freeDirection(body, taken, 20),
			body.rng:NextNumber(5, 9),
			0.4,
			shine,
			Enum.Material.DiamondPlate
		)
		plate.Reflectance = 0.2
	end
	Build.craters(
		body,
		taken,
		5,
		2,
		5,
		Build.shade(metal, 0.75),
		Build.shade(metal, 1.1),
		Enum.Material.Metal
	)

	body.landing = Build.litNear(body, body.axis, 40)
	-- Shiny metal crystals and nuggets of gold and platinum.
	for index = 1, 22 do
		local spot = Build.offset(
			body,
			body.landing,
			body.rng:NextNumber(2, 30),
			body.rng:NextNumber(0, 360)
		)
		local size = body.rng:NextNumber(1.5, 5)
		if index % 4 == 0 then
			local gold = index % 8 == 0
			local nugget = Build.ball(
				body.ground,
				body.center + spot * (body.radius + size * 0.1),
				size * 0.3,
				if gold then Color3.fromRGB(255, 205, 80) else Color3.fromRGB(230, 232, 240),
				Enum.Material.Foil,
				true
			)
			nugget.Reflectance = 0.35
		else
			-- A metal crystal standing up from the ground, a little tilted.
			local tilt = CFrame.Angles(
				body.rng:NextNumber(-0.35, 0.35),
				body.rng:NextNumber(0, 6.28),
				body.rng:NextNumber(-0.35, 0.35)
			)
			local base = CFrame.fromMatrix(
				body.center + spot * (body.radius + size * 0.3),
				spot:Cross(body.axis).Unit,
				spot
			)
			local crystal = Build.part(
				body.ground,
				Enum.PartType.Block,
				Vector3.new(size * 0.5, size * 1.4, size * 0.5),
				base * tilt,
				shine,
				Enum.Material.Metal,
				true
			)
			crystal.Reflectance = 0.3
			crystal.CastShadow = true
		end
	end
	body.visualRadius = 42
end

return Rocky
