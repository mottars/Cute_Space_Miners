--!strict
-- The comet: a small, dark, icy nucleus shaped like a rubber duck, wrapped
-- in a glowing cloud of gas (the coma), with two tails that always point
-- away from the Sun: a straight blue gas tail and a wide, curved dust tail.

local Build = require(script.Parent:WaitForChild("Build"))

local Comet = {}

local ION_TAIL = 2600
local DUST_TAIL = 1900

function Comet.build(body: Build.Body)
	local rock = Build.rgb(body.data.colors.surface, Color3.fromRGB(90, 90, 95))
	local ice = Build.rgb(body.data.colors.accent, Color3.fromRGB(200, 230, 255))
	local nucleus = Build.surface(body, rock, Enum.Material.Slate)
	nucleus.Name = "Nucleus"

	-- A smaller second lobe on a neck: the "duck's head".
	local headDirection = (body.east * 0.8 + body.axis * 0.6).Unit
	local neck = Build.ball(
		body.ground,
		body.center + headDirection * (body.radius - 1),
		8,
		Build.shade(rock, 0.95),
		Enum.Material.Slate,
		true
	)
	neck.CastShadow = true
	local head = Build.ball(
		body.ground,
		body.center + headDirection * (body.radius + 6),
		12,
		Build.shade(rock, 1.05),
		Enum.Material.Slate,
		true
	)
	head.CastShadow = true

	-- Ice shines where the sunlight falls; dark pits elsewhere.
	local taken = { headDirection }
	for _ = 1, 6 do
		local spot =
			Build.offset(body, body.light, body.rng:NextNumber(0, 55), body.rng:NextNumber(0, 360))
		Build.patch(body, spot, body.rng:NextNumber(2.5, 4.5), 0.3, ice, Enum.Material.Snow)
		table.insert(taken, spot)
	end
	for _ = 1, 4 do
		Build.patch(
			body,
			Build.freeDirection(body, taken, 25),
			body.rng:NextNumber(2, 3.5),
			0.3,
			Build.shade(rock, 0.6),
			Enum.Material.Slate
		)
	end

	-- Land near the line between day and night, away from the head.
	local best = body.light
	local bestScore = math.huge
	for bearing = 0, 270, 90 do
		local spot = Build.offset(body, body.light, 65, bearing)
		local score = spot:Dot(headDirection)
		if score < bestScore then
			best = spot
			bestScore = score
		end
	end
	body.landing = best
	Build.rocks(body, body.landing, 12, 25, 0.8, 2.6, Build.shade(rock, 1.15), Enum.Material.Slate)

	-- Jets of gas from the sunlit side.
	local anchor = Build.anchor(body.decorations, body.center, "TailAnchor")
	for index = 1, 3 do
		local spot = Build.offset(body, body.light, body.rng:NextNumber(10, 40), index * 120)
		local attachment = Build.attachment(anchor, body.center + spot * body.radius, spot)
		Build.emitter(attachment, {
			texture = Build.SMOKE_TEXTURE,
			color = ColorSequence.new(Color3.fromRGB(235, 245, 255), ice),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 7),
			}),
			transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(1, 1),
			}),
			lifetime = NumberRange.new(3, 4),
			rate = 10,
			speed = NumberRange.new(10, 14),
			spread = Vector2.new(8, 8),
			lightEmission = 0.5,
		})
	end

	-- The coma: a soft glowing cloud around the nucleus.
	local inner = Build.ball(
		body.decorations,
		body.center,
		55,
		Color3.fromRGB(170, 220, 255),
		Enum.Material.Neon
	)
	inner.Name = "Coma"
	inner.Transparency = 0.86
	Build.pulse(inner, 0.4, 0.84, 0.9)
	local outer = Build.ball(
		body.decorations,
		body.center,
		90,
		Color3.fromRGB(140, 200, 255),
		Enum.Material.Neon
	)
	outer.Name = "OuterComa"
	outer.Transparency = 0.93

	-- The tails point away from the Sun. The dust tail bends back along the
	-- comet's path.
	local away = -body.toSun
	local bend = body.axis:Cross(away)
	bend = if bend.Magnitude > 1e-3 then bend.Unit else body.east
	-- Attachments keep their X axis along the tail, in the away/bend plane.
	local normal = away:Cross(bend).Unit
	local start = Build.attachment(anchor, body.center, normal, away)
	local ionEnd = Build.attachment(anchor, body.center + away * ION_TAIL, normal, away)
	Build.beam(
		anchor,
		start,
		ionEnd,
		ColorSequence.new(Color3.fromRGB(160, 210, 255), Color3.fromRGB(90, 140, 255)),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		70,
		380
	)
	local dustDirection = (away + bend * 0.6).Unit
	local dustEnd = Build.attachment(
		anchor,
		body.center + away * (DUST_TAIL * 0.85) + bend * (DUST_TAIL * 0.4),
		normal,
		dustDirection
	)
	Build.beam(
		anchor,
		start,
		dustEnd,
		ColorSequence.new(Color3.fromRGB(255, 245, 220), Color3.fromRGB(255, 220, 170)),
		NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.5, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		80,
		560,
		DUST_TAIL * 0.35,
		DUST_TAIL * 0.2
	)

	-- Sparkles streaming into the tail.
	local stream = Build.attachment(anchor, body.center + away * (body.radius + 4), away)
	Build.emitter(stream, {
		color = ColorSequence.new(Color3.fromRGB(200, 235, 255), Color3.fromRGB(130, 170, 255)),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 3),
			NumberSequenceKeypoint.new(1, 10),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(6, 9),
		rate = 15,
		speed = NumberRange.new(5, 15),
		spread = Vector2.new(25, 25),
		acceleration = away * 15,
		lightEmission = 1,
	})

	body.visualRadius = 90
end

return Comet
