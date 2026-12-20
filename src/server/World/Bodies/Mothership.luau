--!strict
-- The alien mothership: a round, dark violet ship you can walk on, with
-- glowing purple lights, a glass dome over a glowing core, antennas and
-- spikes, an engine at the bottom and a swirling wormhole portal beside it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VectorMath = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("VectorMath")
)
local Build = require(script.Parent:WaitForChild("Build"))

local Mothership = {}

local TAU = 2 * math.pi
local PORTAL_DISTANCE = 760
local PORTAL_RADIUS = 172
local LIGHT_RINGS = { -50, -25, 25, 50 }

-- A thin disc (cylinder) whose flat faces look along `normal`.
local function disc(
	parent: Instance,
	center: Vector3,
	normal: Vector3,
	radius: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	solid: boolean?
): Part
	local cframe = CFrame.fromMatrix(center, normal.Unit, VectorMath.anyPerpendicular(normal.Unit))
	return Build.part(
		parent,
		Enum.PartType.Cylinder,
		Vector3.new(thickness, radius * 2, radius * 2),
		cframe,
		color,
		material,
		solid
	)
end

local function light(parent: Instance, color: Color3, range: number, brightness: number)
	local pointLight = Instance.new("PointLight")
	pointLight.Color = color
	pointLight.Range = range
	pointLight.Brightness = brightness
	pointLight.Shadows = false
	pointLight.Parent = parent
end

local function buildPortal(body: Build.Body, glow: Color3)
	local direction = body.rotation:VectorToWorldSpace(Vector3.new(0.6, 0.15, 0.8).Unit)
	local center = body.center + direction * PORTAL_DISTANCE
	-- The portal faces the ship: its flat side looks along `direction`.
	local side = VectorMath.anyPerpendicular(direction)
	local rotation = CFrame.fromMatrix(Vector3.zero, side, direction)
	local folder = Instance.new("Folder")
	folder.Name = "Portal"
	folder.Parent = body.decorations

	Build.ring(
		folder,
		center,
		rotation,
		150,
		PORTAL_RADIUS,
		32,
		10,
		Color3.fromRGB(55, 45, 85),
		Enum.Material.Metal
	)
	Build.ring(folder, center, rotation, 138, 150, 32, 6, glow, Enum.Material.Neon)

	-- Layers of glowing light, darkest in the middle; the ship side is in front.
	local front = -direction
	local outer = disc(
		folder,
		center - front * 2,
		direction,
		140,
		1,
		Color3.fromRGB(230, 80, 255),
		Enum.Material.Neon
	)
	outer.Transparency = 0.35
	Build.pulse(outer, 0.5, 0.25, 0.45)
	local middle =
		disc(folder, center, direction, 100, 1, Color3.fromRGB(90, 120, 255), Enum.Material.Neon)
	middle.Transparency = 0.2
	disc(
		folder,
		center + front * 2,
		direction,
		45,
		1,
		Color3.fromRGB(15, 5, 30),
		Enum.Material.SmoothPlastic
	)

	-- Three spiral arms of light that spin (the client sky animates them).
	for arm = 0, 2 do
		for step = 0, 6 do
			local angle = arm / 3 * TAU + step * 0.42
			local radius = 38 + step * 15
			local radial = CFrame.fromAxisAngle(direction, angle):VectorToWorldSpace(side)
			local tangent = direction:Cross(radial)
			local position = center + front * 3.5 + radial * radius
			local piece = Build.part(
				folder,
				Enum.PartType.Block,
				Vector3.new(4 + step * 0.6, 1, 14 + step * 3),
				CFrame.fromMatrix(position, radial, direction, -tangent),
				Color3.fromRGB(255, 170, 255):Lerp(Color3.fromRGB(120, 200, 255), step / 6),
				Enum.Material.Neon
			)
			piece.Transparency = 0.15 + step * 0.08
			Build.spin(piece, direction, center, 0.5)
		end
	end

	-- Glitter swirling out of the portal, and a purple glow.
	local anchor = Build.anchor(folder, center + front * 4, "PortalAnchor")
	local attachment = Build.attachment(anchor, center + front * 4, front)
	Build.emitter(attachment, {
		color = ColorSequence.new(Color3.fromRGB(255, 140, 255), Color3.fromRGB(120, 190, 255)),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 2),
			NumberSequenceKeypoint.new(0.5, 7),
			NumberSequenceKeypoint.new(1, 0),
		}),
		transparency = NumberSequence.new(0.1),
		lifetime = NumberRange.new(3, 5),
		rate = 20,
		speed = NumberRange.new(10, 22),
		spread = Vector2.new(70, 70),
		lightEmission = 1,
		rotSpeed = NumberRange.new(-90, 90),
		lockedToPart = true,
	})
	light(anchor, glow, 60, 4)
end

function Mothership.build(body: Build.Body)
	local hull = Build.rgb(body.data.colors.surface, Color3.fromRGB(70, 60, 120))
	local glow = Build.rgb(body.data.colors.accent, Color3.fromRGB(170, 90, 255))
	local radius = body.radius
	local main = Build.surface(body, hull, Enum.Material.Metal)
	main.Name = "Hull"
	main.Reflectance = 0.08

	local sunLongitude = Build.sunLongitude(body)
	body.landing = Build.litNear(body, Build.dir(body, 42, sunLongitude), 0)
	local taken = { body.landing, body.axis, -body.axis }

	-- Hull plates.
	for _ = 1, 14 do
		local spot = Build.freeDirection(body, taken, 16)
		Build.patch(
			body,
			spot,
			body.rng:NextNumber(25, 45),
			0.4,
			Build.shade(hull, body.rng:NextNumber(1.05, 1.18)),
			Enum.Material.DiamondPlate
		)
	end

	-- A belt around the middle with blinking lights, and glowing rings.
	Build.part(
		body.ground,
		Enum.PartType.Cylinder,
		Vector3.new(26, radius * 2 + 2.4, radius * 2 + 2.4),
		CFrame.fromMatrix(body.center, body.axis, body.east),
		Build.shade(hull, 0.75),
		Enum.Material.Metal,
		true
	)
	for index = 0, 23 do
		local angle = index / 24 * TAU
		local outward = body.east * math.cos(angle) + body.front * math.sin(angle)
		local lamp = Build.ball(
			body.decorations,
			body.center + outward * (radius + 1.4),
			2.6,
			glow,
			Enum.Material.Neon
		)
		if index % 3 == 0 then
			Build.pulse(lamp, 1.2, 0, 0.6)
		end
	end
	for _, latitude in LIGHT_RINGS do
		local height = radius * math.sin(math.rad(latitude))
		local ringRadius = radius * math.cos(math.rad(latitude)) + 0.6
		disc(
			body.decorations,
			body.center + body.axis * height,
			body.axis,
			ringRadius,
			1.2,
			glow,
			Enum.Material.Neon
		)
	end

	-- The glass dome on top, with a glowing core inside.
	local dome = Build.capOn(
		body.ground,
		body.center,
		radius,
		body.axis,
		70,
		48,
		Color3.fromRGB(190, 160, 255),
		Enum.Material.Glass,
		true
	)
	dome.Name = "Dome"
	-- Mostly see-through, but clearly there: you can walk on it, and at
	-- 0.45 it looked like sky (you seemed to float over the ship).
	dome.Transparency = 0.25
	local base = math.sqrt(radius * radius - 70 * 70)
	disc(
		body.decorations,
		body.center + body.axis * base,
		body.axis,
		71,
		2.5,
		glow,
		Enum.Material.Neon
	)
	local core = Build.ball(
		body.decorations,
		body.center + body.axis * (radius + 14),
		16,
		Color3.fromRGB(255, 90, 220),
		Enum.Material.Neon
	)
	core.Name = "Core"
	Build.pulse(core, 0.6, 0, 0.35)
	light(core, glow, 60, 3)

	-- Antennas around the dome.
	for index = 1, 4 do
		local spot = Build.offset(body, body.axis, 22, index * 90 + 45)
		local foot = body.center + spot * radius
		Build.part(
			body.decorations,
			Enum.PartType.Cylinder,
			Vector3.new(36, 1.4, 1.4),
			CFrame.fromMatrix(foot + spot * 18, spot, VectorMath.anyPerpendicular(spot)),
			Color3.fromRGB(150, 140, 190),
			Enum.Material.Metal
		)
		local tip = Build.ball(body.decorations, foot + spot * 37, 2.2, glow, Enum.Material.Neon)
		Build.pulse(tip, 0.9 + index * 0.2, 0, 0.5)
	end

	-- Spikes: stacked cylinders ending in glowing tips.
	for _ = 1, 10 do
		local spot = Build.freeDirection(body, taken, 25, function(candidate)
			return math.abs(candidate:Dot(body.axis)) < 0.15 or candidate:Dot(body.axis) > 0.8
		end)
		local across = VectorMath.anyPerpendicular(spot)
		for level = 1, 3 do
			local width = 9 - level * 2.4
			Build.part(
				body.decorations,
				Enum.PartType.Cylinder,
				Vector3.new(13, width * 2, width * 2),
				CFrame.fromMatrix(body.center + spot * (radius + (level - 0.5) * 12), spot, across),
				Build.shade(hull, 0.85 + level * 0.1),
				Enum.Material.Metal
			)
		end
		Build.ball(
			body.decorations,
			body.center + spot * (radius + 38),
			2.5,
			glow,
			Enum.Material.Neon
		)
	end

	-- The engine at the bottom: a glowing ring and a purple exhaust.
	local bottom = -body.axis
	Build.ring(
		body.decorations,
		body.center + bottom * (radius - 8),
		body.rotation,
		62,
		78,
		24,
		4,
		glow,
		Enum.Material.Neon
	)
	local nozzle = Build.capOn(
		body.ground,
		body.center,
		radius,
		bottom,
		50,
		6,
		Color3.fromRGB(40, 30, 60),
		Enum.Material.Metal,
		true
	)
	local nozzleCenter, nozzleRadius = Build.sphereOf(nozzle)
	Build.capOn(
		body.decorations,
		nozzleCenter,
		nozzleRadius,
		bottom,
		30,
		1,
		glow,
		Enum.Material.Neon
	)
	local exhaust = Build.anchor(body.decorations, body.center, "ExhaustAnchor")
	local attachment = Build.attachment(exhaust, body.center + bottom * (radius + 8), bottom)
	Build.emitter(attachment, {
		color = ColorSequence.new(Color3.fromRGB(220, 120, 255), Color3.fromRGB(110, 80, 255)),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 6),
			NumberSequenceKeypoint.new(0.5, 18),
			NumberSequenceKeypoint.new(1, 0),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(3, 5),
		rate = 12,
		speed = NumberRange.new(15, 25),
		spread = Vector2.new(20, 20),
		lightEmission = 1,
	})

	buildPortal(body, glow)
	body.visualRadius = PORTAL_DISTANCE + PORTAL_RADIUS
end

return Mothership
