--!strict
-- Builds the cute alien robots of the other planets out of plain parts: a
-- pastel body (ball, box or pill) with one big glowing eye, pink cheeks and
-- a few "extras" that tell what the robot does on its world.
--
-- Like the Earth's drones, a robot is unanchored and server-owned and is
-- moved by the targets of an AlignPosition and an AlignOrientation
-- (Workspace.Gravity is 0). Nothing collides; the body part (named "Body",
-- the PrimaryPart) is the one attacks look for.
--
-- Extras: "propeller", "mirrors", "balloon", "drill", "legs", "fins",
-- "magnet", "flame", "dish", "tank", "spikes", "sail", "whirl", "visor",
-- "antenna". Chiefs also get a crown. Parts the client spins hang on a
-- Motor6D named "SpinMotor" (see Controllers/RobotController).

local ServerRoot = script.Parent.Parent
local Build = require(ServerRoot:WaitForChild("Story"):WaitForChild("Build"))
local Catalog = require(script.Parent:WaitForChild("Catalog"))

local Looks = {}

export type Built = {
	model: Model,
	body: BasePart,
	alignPosition: AlignPosition,
	alignOrientation: AlignOrientation,
	parts: { BasePart },
}

local WHITE = Color3.fromRGB(252, 248, 255)
local METAL = Color3.fromRGB(200, 200, 220)
local PUPIL = Color3.fromRGB(44, 20, 66)
local CHEEK = Color3.fromRGB(255, 160, 210)
local GOLD = Color3.fromRGB(255, 214, 90)

-- Builds a robot whose body sits at `cframe` (UpVector away from the body
-- it lives on, LookVector where its eye looks). Not parented.
function Looks.build(kind: Catalog.Kind, cframe: CFrame, chief: boolean): Built
	local look = kind.look
	local s = kind.size * (if chief then Catalog.CHIEF_SIZE else 1)
	local r = s / 2
	local model = Instance.new("Model")
	model.Name = if chief then "RoboChefe" else "Robo"
	local parts: { BasePart } = {}

	local shape = Enum.PartType.Ball
	local bodySize = Vector3.one * s
	if look.shape == "box" then
		shape = Enum.PartType.Block
		bodySize = Vector3.new(s, s * 0.9, s * 0.85)
	elseif look.shape == "pill" then
		shape = Enum.PartType.Cylinder
		bodySize = Vector3.new(s * 1.15, s * 0.85, s * 0.85)
	end
	local bodyColor = look.colors[math.random(1, #look.colors)]
	-- Cylinders run along X, so a pill stands up with X along "up".
	local bodyCFrame = if shape == Enum.PartType.Cylinder
		then cframe * CFrame.Angles(0, 0, math.pi / 2)
		else cframe
	local body = Build.part(model, "Body", shape, bodySize, bodyCFrame, bodyColor)
	body.Anchored = false
	body.CanQuery = true
	model.PrimaryPart = body
	table.insert(parts, body)

	-- A piece placed at an offset from the robot's frame (not the pill's
	-- turned frame) and welded to `to` (the body by default).
	local function piece(
		name: string,
		partShape: Enum.PartType,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		to: BasePart?
	): Part
		local part = Build.part(model, name, partShape, size, cframe * offset, color, material)
		part.Anchored = false
		part.Massless = true
		Build.weld(part, to or body)
		table.insert(parts, part)
		return part
	end

	local front = if look.shape == "ball" then r else r * 0.85
	local visor = table.find(look.extras, "visor") ~= nil

	-- Face: a big eye (or a visor), a pupil and cheeks.
	if visor then
		local bar = piece(
			"Eye",
			Enum.PartType.Block,
			Vector3.new(s * 0.75, s * 0.16, s * 0.12),
			CFrame.new(0, r * 0.15, -front - s * 0.02),
			look.eye,
			Enum.Material.Neon
		)
		local barLight = Build.light(bar, look.eye, 8, 1.5)
		barLight.Name = "EyeLight"
	else
		piece(
			"EyeWhite",
			Enum.PartType.Ball,
			Vector3.one * s * 0.56,
			CFrame.new(0, r * 0.12, -front + s * 0.18),
			WHITE
		)
		local eye = piece(
			"Eye",
			Enum.PartType.Ball,
			Vector3.one * s * 0.32,
			CFrame.new(0, r * 0.12, -front - s * 0.02),
			look.eye,
			Enum.Material.Neon
		)
		local eyeLight = Build.light(eye, look.eye, 8, 1.5)
		eyeLight.Name = "EyeLight"
		piece(
			"Pupil",
			Enum.PartType.Ball,
			Vector3.one * s * 0.15,
			CFrame.new(0, r * 0.12, -front - s * 0.16),
			PUPIL
		)
	end
	for _, side in { -1, 1 } do
		piece(
			"Cheek",
			Enum.PartType.Ball,
			Vector3.one * s * 0.15,
			CFrame.new(side * r * 0.5, -r * 0.2, -front + s * 0.06),
			CHEEK
		)
	end
	-- A neon belt so every robot shows its accent color.
	piece(
		"Belt",
		Enum.PartType.Cylinder,
		Vector3.new(s * 0.13, s * 1.04, s * 1.04),
		CFrame.new(0, -r * 0.25, 0) * CFrame.Angles(0, 0, math.pi / 2),
		look.accent,
		Enum.Material.Neon
	)

	local function spinner(name: string, offset: CFrame, size: Vector3, color: Color3): Part
		local blade = Build.part(
			model,
			name,
			Enum.PartType.Block,
			size,
			cframe * offset,
			color,
			Enum.Material.SmoothPlastic
		)
		blade.Anchored = false
		blade.Massless = true
		table.insert(parts, blade)
		local motor = Instance.new("Motor6D")
		motor.Name = "SpinMotor"
		motor.Part0 = body
		motor.Part1 = blade
		motor.C0 = bodyCFrame:ToObjectSpace(cframe * offset)
		motor.C1 = CFrame.identity
		motor.Parent = blade
		return blade
	end

	for _, extra in look.extras do
		if extra == "propeller" then
			local top = CFrame.new(0, r + s * 0.18, 0)
			local blade = spinner("Propeller", top, Vector3.new(s, s * 0.04, s * 0.15), WHITE)
			piece(
				"Propeller2",
				Enum.PartType.Block,
				Vector3.new(s * 0.15, s * 0.04, s),
				top,
				Color3.fromRGB(255, 236, 140),
				nil,
				blade
			)
		elseif extra == "mirrors" then
			for index = 0, 3 do
				local angle = index * math.pi / 2 + math.pi / 4
				local mirror = piece(
					"Mirror",
					Enum.PartType.Block,
					Vector3.new(s * 0.5, s * 0.5, s * 0.06),
					CFrame.Angles(0, angle, 0) * CFrame.new(0, r * 0.1, -r * 1.05),
					Color3.fromRGB(230, 240, 255),
					Enum.Material.Glass
				)
				mirror.Reflectance = 0.6
			end
		elseif extra == "balloon" then
			piece(
				"Balloon",
				Enum.PartType.Ball,
				Vector3.one * s * 1.7,
				CFrame.new(0, r + s * 1.2, 0),
				look.colors[1]:Lerp(Color3.fromRGB(255, 255, 255), 0.3)
			)
			piece(
				"String",
				Enum.PartType.Cylinder,
				Vector3.new(s * 0.5, s * 0.06, s * 0.06),
				CFrame.new(0, r + s * 0.2, 0) * CFrame.Angles(0, 0, math.pi / 2),
				METAL
			)
			piece(
				"Nozzle",
				Enum.PartType.Ball,
				Vector3.one * s * 0.3,
				CFrame.new(0, -r, 0),
				look.accent,
				Enum.Material.Neon
			)
		elseif extra == "drill" then
			for step = 0, 2 do
				local width = s * (0.5 - step * 0.14)
				piece(
					"Drill",
					Enum.PartType.Cylinder,
					Vector3.new(s * 0.22, width, width),
					CFrame.new(0, -r - s * (0.05 + step * 0.2), 0)
						* CFrame.Angles(0, 0, math.pi / 2),
					if step % 2 == 0 then METAL else look.accent,
					if step % 2 == 0 then Enum.Material.Metal else Enum.Material.Neon
				)
			end
		elseif extra == "legs" then
			for _, x in { -1, 1 } do
				piece(
					"Foot",
					Enum.PartType.Ball,
					Vector3.new(s * 0.34, s * 0.22, s * 0.42),
					CFrame.new(x * r * 0.5, -r * 0.95, -r * 0.1),
					look.colors[1]:Lerp(Color3.new(0, 0, 0), 0.15)
				)
			end
		elseif extra == "fins" then
			for _, x in { -1, 1 } do
				piece(
					"Fin",
					Enum.PartType.Wedge,
					Vector3.new(s * 0.08, s * 0.5, s * 0.7),
					CFrame.new(x * r * 1.02, 0, r * 0.3),
					look.accent
				)
			end
		elseif extra == "magnet" then
			for _, x in { -1, 1 } do
				piece(
					"Magnet",
					Enum.PartType.Block,
					Vector3.new(s * 0.18, s * 0.55, s * 0.18),
					CFrame.new(x * r * 0.35, r + s * 0.2, 0),
					Color3.fromRGB(255, 80, 90)
				)
				piece(
					"MagnetTip",
					Enum.PartType.Block,
					Vector3.new(s * 0.19, s * 0.14, s * 0.19),
					CFrame.new(x * r * 0.35, r + s * 0.5, 0),
					WHITE
				)
			end
		elseif extra == "flame" then
			local flame = piece(
				"Flame",
				Enum.PartType.Ball,
				Vector3.one * s * 0.32,
				CFrame.new(0, r + s * 0.08, r * 0.3),
				look.accent,
				Enum.Material.Neon
			)
			Build.particles(flame, "Fire", {
				texture = Build.Textures.Fire,
				color = ColorSequence.new(look.accent),
				size = Build.numbers({ s * 0.25, 0 }),
				lifetime = NumberRange.new(0.3, 0.5),
				rate = 12,
				speed = NumberRange.new(2, 3),
				lightEmission = 1,
			})
		elseif extra == "dish" then
			piece(
				"Mast",
				Enum.PartType.Cylinder,
				Vector3.new(s * 0.4, s * 0.08, s * 0.08),
				CFrame.new(0, r + s * 0.15, 0) * CFrame.Angles(0, 0, math.pi / 2),
				METAL
			)
			spinner(
				"Dish",
				CFrame.new(0, r + s * 0.4, 0),
				Vector3.new(s * 0.7, s * 0.06, s * 0.16),
				look.accent
			)
		elseif extra == "tank" then
			local tank = piece(
				"Tank",
				Enum.PartType.Cylinder,
				Vector3.new(s * 0.7, s * 0.45, s * 0.45),
				CFrame.new(0, 0, r * 0.95) * CFrame.Angles(0, 0, math.pi / 2),
				Color3.fromRGB(190, 236, 255),
				Enum.Material.Glass
			)
			tank.Transparency = 0.3
		elseif extra == "spikes" then
			for index = 0, 4 do
				local angle = index / 5 * math.pi * 2
				piece(
					"Crystal",
					Enum.PartType.Block,
					Vector3.new(s * 0.14, s * 0.32, s * 0.14),
					CFrame.Angles(0, angle, 0)
						* CFrame.new(0, r * 0.55, r * 0.75)
						* CFrame.Angles(math.rad(35), 0, math.rad(45)),
					look.accent,
					Enum.Material.Neon
				)
			end
		elseif extra == "sail" then
			piece(
				"Hull",
				Enum.PartType.Cylinder,
				Vector3.new(s * 1.5, s * 0.5, s * 0.5),
				CFrame.new(0, -r * 0.85, 0) * CFrame.Angles(0, math.pi / 2, 0),
				look.accent
			)
			piece(
				"Sail",
				Enum.PartType.Wedge,
				Vector3.new(s * 0.06, s * 0.9, s * 0.7),
				CFrame.new(0, r + s * 0.4, r * 0.2),
				WHITE
			)
		elseif extra == "whirl" then
			local ring = spinner(
				"Whirl",
				CFrame.new(0, -r * 0.2, 0),
				Vector3.new(s * 1.6, s * 0.05, s * 0.28),
				look.accent
			)
			ring.Transparency = 0.35
		elseif extra == "antenna" then
			piece(
				"Antenna",
				Enum.PartType.Cylinder,
				Vector3.new(s * 0.45, s * 0.06, s * 0.06),
				CFrame.new(r * 0.3, r + s * 0.15, 0) * CFrame.Angles(0, 0, math.pi / 2),
				METAL
			)
			piece(
				"AntennaTip",
				Enum.PartType.Ball,
				Vector3.one * s * 0.16,
				CFrame.new(r * 0.3, r + s * 0.4, 0),
				look.accent,
				Enum.Material.Neon
			)
		end
	end

	if chief then
		for index = 0, 4 do
			local angle = index / 5 * math.pi * 2
			piece(
				"Crown",
				Enum.PartType.Wedge,
				Vector3.new(s * 0.08, s * 0.22, s * 0.16),
				CFrame.Angles(0, angle, 0) * CFrame.new(0, r * 0.95, r * 0.35),
				GOLD,
				Enum.Material.Neon
			)
		end
	end

	if look.ghost then
		for _, part in parts do
			part:SetAttribute("BaseTransparency", part.Transparency)
			part.Transparency = 0.5 + part.Transparency * 0.5
		end
	end

	-- Flying: hold a position and an orientation (targets set by RobotSystem).
	local attachment = Instance.new("Attachment")
	attachment.Name = "Align"
	attachment.Parent = body
	-- The pill's body is turned; keep the attachment in the robot's frame.
	attachment.CFrame = body.CFrame:ToObjectSpace(cframe)

	local alignPosition = Instance.new("AlignPosition")
	alignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPosition.Attachment0 = attachment
	alignPosition.MaxForce = 1e6
	alignPosition.MaxVelocity = 10
	alignPosition.Responsiveness = 20
	alignPosition.Position = cframe.Position
	alignPosition.Parent = body

	local alignOrientation = Instance.new("AlignOrientation")
	alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOrientation.Attachment0 = attachment
	alignOrientation.MaxTorque = 1e6
	alignOrientation.MaxAngularVelocity = 8
	alignOrientation.Responsiveness = 18
	alignOrientation.CFrame = cframe.Rotation
	alignOrientation.Parent = body

	return {
		model = model,
		body = body,
		alignPosition = alignPosition,
		alignOrientation = alignOrientation,
		parts = parts,
	}
end

return Looks
