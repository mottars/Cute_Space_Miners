--!strict
-- The Sun: a glowing Neon ball with sunspots, layered see-through corona
-- shells, fiery flares (particles) and prominence loops (beams). Nobody can
-- land on it; a viewpoint platform floats on the side facing the Earth.

local Build = require(script.Parent:WaitForChild("Build"))

local Sun = {}

local CORONA = {
	{ scale = 1.05, color = Color3.fromRGB(255, 190, 70), transparency = 0.5 },
	{ scale = 1.14, color = Color3.fromRGB(255, 160, 55), transparency = 0.72 },
	{ scale = 1.3, color = Color3.fromRGB(255, 130, 50), transparency = 0.86 },
	{ scale = 1.5, color = Color3.fromRGB(255, 110, 60), transparency = 0.94 },
}
local SPOTS = 7
local FLARES = 22
local LOOPS = 8
local VIEWPOINT_DISTANCE = 1.6 -- radii from the centre

function Sun.build(body: Build.Body)
	local radius = body.radius
	local surface = Build.rgb(body.data.colors.surface, Color3.fromRGB(255, 196, 64))
	local accent = Build.rgb(body.data.colors.accent, Color3.fromRGB(255, 120, 40))

	local core = Build.ball(body.decorations, body.center, radius, surface, Enum.Material.Neon)
	core.Name = "Core"

	-- Sunspots: a dark centre in a lighter halo.
	local taken: { Vector3 } = {}
	for _ = 1, SPOTS do
		local direction = Build.freeDirection(body, taken, 18, function(candidate)
			return math.abs(candidate:Dot(body.axis)) > 0.6
		end)
		local size = body.rng:NextNumber(70, 150)
		Build.capOn(
			body.decorations,
			body.center,
			radius,
			direction,
			size,
			5,
			Color3.fromRGB(235, 140, 40),
			Enum.Material.Neon
		)
		Build.capOn(
			body.decorations,
			body.center,
			radius,
			direction,
			size * 0.5,
			7,
			Color3.fromRGB(170, 70, 25),
			Enum.Material.Neon
		)
	end

	for index, shell in CORONA do
		local part = Build.ball(
			body.decorations,
			body.center,
			radius * shell.scale,
			shell.color,
			Enum.Material.Neon
		)
		part.Name = "Corona"
		part.Transparency = shell.transparency
		if index >= 2 then
			Build.pulse(
				part,
				0.15 + index * 0.05,
				shell.transparency,
				math.min(shell.transparency + 0.05, 0.98)
			)
		end
	end

	local anchor = Build.anchor(body.decorations, body.center, "FlareAnchor")
	local flameColor = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 150)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 150, 50)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(230, 60, 30)),
	})
	for _ = 1, FLARES do
		local direction = body.rng:NextUnitVector()
		local attachment =
			Build.attachment(anchor, body.center + direction * radius * 1.01, direction)
		Build.emitter(attachment, {
			texture = Build.FIRE_TEXTURE,
			color = flameColor,
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 60),
				NumberSequenceKeypoint.new(0.5, 100),
				NumberSequenceKeypoint.new(1, 40),
			}),
			transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(0.7, 0.5),
				NumberSequenceKeypoint.new(1, 1),
			}),
			lifetime = NumberRange.new(6, 9),
			rate = 3,
			speed = NumberRange.new(50, 90),
			spread = Vector2.new(30, 30),
			acceleration = -direction * 16,
			lightEmission = 1,
			rotSpeed = NumberRange.new(-20, 20),
		})
	end

	-- Prominences: glowing loops that arch out of the surface.
	local loopColor = ColorSequence.new(Color3.fromRGB(255, 130, 60), Color3.fromRGB(255, 80, 50))
	local loopTransparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	for _ = 1, LOOPS do
		local foot = body.rng:NextUnitVector()
		local other =
			Build.offset(body, foot, body.rng:NextNumber(8, 16), body.rng:NextNumber(0, 360))
		local a = Build.attachment(anchor, body.center + foot * radius, other - foot, foot)
		local b = Build.attachment(anchor, body.center + other * radius, foot - other, -other)
		local height = body.rng:NextNumber(250, 520)
		Build.beam(anchor, a, b, loopColor, loopTransparency, 70, 90, height, height)
	end

	body.visualRadius = radius * CORONA[#CORONA].scale

	-- The viewpoint faces the Earth, a little to the north.
	local look = Build.offset(body, body.front, 20, 0)
	Build.viewpoint(body, look, radius * VIEWPOINT_DISTANCE, accent)
	body.landing = look
end

return Sun
