--!strict
-- The Escavador Colossal: the first alien robot. A giant round tripod with
-- one big eye, angry brows, pink cheeks, a neon belt and a huge drill
-- underneath, about 70 studs tall, built from plain anchored parts.
--
-- Its three power cores (on the shins, low enough to reach from the ground)
-- are Models with EnemyId = "nucleo", Health, MaxHealth and Shielded.
-- StorySystem tags them Enemy once the robot is drilling.
--
-- Local frame of the build: origin on the ground under the robot, +Y up
-- (away from the planet), -Z forward (where the eye looks).

local Build = require(script.Parent:WaitForChild("Build"))

local Colossal = {}

Colossal.CORE_HEALTH = 250

export type Colossal = {
	model: Model, -- PrimaryPart = Root, at the local origin
	root: BasePart,
	body: Model, -- sags when the robot powers down
	drill: Model, -- PrimaryPart = Hub; clients spin it around its up axis
	cores: { Model },
	hatch: Attachment, -- drones come out here
	smoke: { ParticleEmitter }, -- dark smoke from the chimneys
	dust: { ParticleEmitter }, -- dust around the drill
	thrusters: { ParticleEmitter }, -- flames while coming down
	sparks: { ParticleEmitter }, -- sparks of the broken cores
}

-- Finds the ground below a world point (for the feet).
export type GroundFinder = (point: Vector3) -> Vector3?

local COLORS = table.freeze({
	Body = Color3.fromRGB(186, 172, 244),
	BodyDark = Color3.fromRGB(128, 112, 204),
	Leg = Color3.fromRGB(162, 150, 230),
	Foot = Color3.fromRGB(112, 98, 186),
	Accent = Color3.fromRGB(196, 92, 255),
	Eye = Color3.fromRGB(255, 84, 196),
	EyeWhite = Color3.fromRGB(252, 246, 255),
	Pupil = Color3.fromRGB(44, 20, 66),
	Brow = Color3.fromRGB(80, 58, 134),
	Cheek = Color3.fromRGB(255, 164, 212),
	Metal = Color3.fromRGB(208, 208, 228),
	MetalDark = Color3.fromRGB(150, 150, 180),
	Core = Color3.fromRGB(110, 244, 255),
	Shield = Color3.fromRGB(205, 150, 255),
	Dark = Color3.fromRGB(62, 58, 84),
})

local SHIELD_TRANSPARENCY = 0.2

-- Makes a part block players, rays and the camera, and cast a shadow.
local function solid(part: Part): Part
	part.CanCollide = true
	part.CanQuery = true
	part.CastShadow = true
	return part
end

function Colossal.build(place: CFrame, findGround: GroundFinder): Colossal
	local up = place.UpVector

	local model = Instance.new("Model")
	model.Name = "EscavadorColossal"

	local function at(position: Vector3): CFrame
		return place * CFrame.new(position)
	end
	local function point(position: Vector3): Vector3
		return place:PointToWorldSpace(position)
	end
	local function vector(direction: Vector3): Vector3
		return place:VectorToWorldSpace(direction)
	end
	-- A cylinder standing upright (its X axis along the local up).
	local function vertical(position: Vector3): CFrame
		return place * CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	end
	local function outwardCylinder(
		parent: Instance,
		name: string,
		position: Vector3,
		normal: Vector3,
		size: Vector3,
		color: Color3,
		material: Enum.Material?
	): Part
		return Build.part(
			parent,
			name,
			Enum.PartType.Cylinder,
			size,
			Build.alongX(point(position), vector(normal)),
			color,
			material
		)
	end

	local root = Build.part(model, "Root", Enum.PartType.Block, Vector3.one, place, COLORS.Body)
	root.Transparency = 1
	model.PrimaryPart = root

	----------------------------------------------------------------------
	-- Body: shell, belt, cap and antenna, the eye, chimneys and thrusters
	----------------------------------------------------------------------
	local body = Instance.new("Model")
	body.Name = "Body"
	body.Parent = model

	local center = Vector3.new(0, 40, 0)
	local shell = solid(
		Build.part(body, "Shell", Enum.PartType.Ball, Vector3.one * 34, at(center), COLORS.Body)
	)
	body.PrimaryPart = shell

	Build.part(
		body,
		"Belt",
		Enum.PartType.Cylinder,
		Vector3.new(3, 34.6, 34.6),
		vertical(center),
		COLORS.Accent,
		Enum.Material.Neon
	)
	Build.part(
		body,
		"Cap",
		Enum.PartType.Cylinder,
		Vector3.new(2.5, 15, 15),
		vertical(Vector3.new(0, 56.2, 0)),
		COLORS.BodyDark
	)
	Build.part(
		body,
		"Dome",
		Enum.PartType.Ball,
		Vector3.one * 12,
		at(Vector3.new(0, 58, 0)),
		COLORS.Body
	)
	Build.cylinder(
		body,
		"Antenna",
		point(Vector3.new(0, 63, 0)),
		point(Vector3.new(0, 70, 0)),
		0.9,
		COLORS.Metal,
		Enum.Material.Metal
	)
	local tip = Build.part(
		body,
		"AntennaTip",
		Enum.PartType.Ball,
		Vector3.one * 3,
		at(Vector3.new(0, 71, 0)),
		COLORS.Accent,
		Enum.Material.Neon
	)
	Build.light(tip, COLORS.Accent, 18, 2)

	-- The big eye, with a glint, angry brows and blushing cheeks.
	Build.part(
		body,
		"EyeWhite",
		Enum.PartType.Ball,
		Vector3.one * 14,
		at(Vector3.new(0, 42, -12.5)),
		COLORS.EyeWhite
	)
	local iris = Build.part(
		body,
		"Iris",
		Enum.PartType.Ball,
		Vector3.one * 8.4,
		at(Vector3.new(0, 42, -16.4)),
		COLORS.Eye,
		Enum.Material.Neon
	)
	Build.light(iris, COLORS.Eye, 34, 3)
	Build.part(
		body,
		"Pupil",
		Enum.PartType.Ball,
		Vector3.one * 4.4,
		at(Vector3.new(0, 42, -19.6)),
		COLORS.Pupil
	)
	Build.part(
		body,
		"Glint",
		Enum.PartType.Ball,
		Vector3.one * 1.6,
		at(Vector3.new(1.4, 43.4, -20)),
		Color3.new(1, 1, 1),
		Enum.Material.Neon
	)
	for _, side in { -1, 1 } do
		Build.part(
			body,
			"Brow",
			Enum.PartType.Block,
			Vector3.new(5.5, 1.8, 2.4),
			at(Vector3.new(3.2 * side, 50.4, -13.2))
				* CFrame.Angles(0, -0.35 * side, 0)
				* CFrame.Angles(0, 0, 0.32 * side),
			COLORS.Brow
		)
		local cheek = Vector3.new(9.5 * side, 37.5, -13.9)
		outwardCylinder(
			body,
			"Cheek",
			cheek,
			cheek - center,
			Vector3.new(0.6, 4.4, 4.4),
			COLORS.Cheek
		)
	end

	-- Chimneys on the back: the dark smoke (pollution) comes out here.
	local smoke: { ParticleEmitter } = {}
	for _, side in { -1, 1 } do
		local bottom = Vector3.new(5 * side, 50, 11)
		local top = Vector3.new(6.5 * side, 58, 15.5)
		solid(Build.cylinder(body, "Chimney", point(bottom), point(top), 3.6, COLORS.BodyDark))
		outwardCylinder(
			body,
			"ChimneyRim",
			top,
			top - bottom,
			Vector3.new(0.8, 4.2, 4.2),
			COLORS.Accent,
			Enum.Material.Neon
		)
		local vent = Build.part(
			body,
			"Vent",
			Enum.PartType.Block,
			Vector3.one,
			at(top + Vector3.new(0, 0.6, 0)),
			COLORS.Body
		)
		vent.Transparency = 1
		table.insert(
			smoke,
			Build.particles(vent, "Smoke", {
				texture = Build.Textures.Smoke,
				color = ColorSequence.new(
					Color3.fromRGB(64, 58, 62),
					Color3.fromRGB(122, 112, 114)
				),
				size = Build.numbers({ 3, 9, 16 }),
				transparency = Build.numbers({ 0.15, 0.4, 1 }),
				lifetime = NumberRange.new(6, 9),
				rate = 7,
				speed = NumberRange.new(5, 8),
				spread = 18,
				acceleration = up * 1.5,
				rotSpeed = NumberRange.new(-20, 20),
				enabled = false,
			})
		)
	end

	-- The hatch on the back, where drones fly out.
	outwardCylinder(
		body,
		"HatchRing",
		Vector3.new(0, 44, 16.4),
		Vector3.zAxis,
		Vector3.new(0.8, 7, 7),
		COLORS.Accent,
		Enum.Material.Neon
	)
	local hatch = Instance.new("Attachment")
	hatch.Name = "Hatch"
	hatch.Position = Vector3.new(0, 4, 20) -- relative to the shell's centre
	hatch.Parent = shell

	-- Thrusters under the body, for the landing.
	local thrusters: { ParticleEmitter } = {}
	for index = 0, 2 do
		local angle = index * (math.pi * 2 / 3)
		local spot = Vector3.new(math.sin(angle), 0, -math.cos(angle)) * 9 + Vector3.new(0, 25, 0)
		Build.part(
			body,
			"Thruster",
			Enum.PartType.Cylinder,
			Vector3.new(3, 4.6, 4.6),
			vertical(spot),
			COLORS.BodyDark
		)
		Build.part(
			body,
			"ThrusterGlow",
			Enum.PartType.Cylinder,
			Vector3.new(0.6, 3.6, 3.6),
			vertical(spot - Vector3.new(0, 1.6, 0)),
			COLORS.Accent,
			Enum.Material.Neon
		)
		local nozzle = Build.part(
			body,
			"Nozzle",
			Enum.PartType.Block,
			Vector3.one,
			at(spot - Vector3.new(0, 2, 0)),
			COLORS.Body
		)
		nozzle.Transparency = 1
		table.insert(
			thrusters,
			Build.particles(nozzle, "Flame", {
				texture = Build.Textures.Fire,
				color = ColorSequence.new(
					Color3.fromRGB(255, 150, 240),
					Color3.fromRGB(150, 90, 255)
				),
				size = Build.numbers({ 3, 1.2, 0 }),
				transparency = Build.numbers({ 0, 0.3, 1 }),
				lifetime = NumberRange.new(0.4, 0.7),
				rate = 50,
				speed = NumberRange.new(18, 26),
				spread = 8,
				lightEmission = 1,
				direction = Enum.NormalId.Bottom,
				enabled = false,
			})
		)
	end

	-- The drill's housing (the bit itself spins, see below).
	solid(
		Build.part(
			body,
			"DrillHousing",
			Enum.PartType.Cylinder,
			Vector3.new(8, 18, 18),
			vertical(Vector3.new(0, 21, 0)),
			COLORS.BodyDark
		)
	)
	Build.part(
		body,
		"HousingRing",
		Enum.PartType.Cylinder,
		Vector3.new(1.2, 18.6, 18.6),
		vertical(Vector3.new(0, 17.6, 0)),
		COLORS.Accent,
		Enum.Material.Neon
	)

	----------------------------------------------------------------------
	-- Three sturdy legs, each with a power core on the shin
	----------------------------------------------------------------------
	local legs = Instance.new("Model")
	legs.Name = "Legs"
	legs.Parent = model

	local coresFolder = Instance.new("Folder")
	coresFolder.Name = "Cores"
	coresFolder.Parent = model

	local cores: { Model } = {}
	local sparks: { ParticleEmitter } = {}

	local function makeCore(index: number, position: Vector3): Model
		local core = Instance.new("Model")
		core.Name = "Core" .. index
		local ball = Build.part(
			core,
			"Core",
			Enum.PartType.Ball,
			Vector3.one * 5.2,
			at(position),
			COLORS.Core,
			Enum.Material.Neon
		)
		ball.CanQuery = true
		Build.light(ball, COLORS.Core, 16, 2.5)
		table.insert(
			sparks,
			Build.particles(ball, "BrokenSparks", {
				color = ColorSequence.new(
					Color3.fromRGB(255, 200, 120),
					Color3.fromRGB(210, 120, 255)
				),
				size = Build.numbers({ 0.6, 0 }),
				lifetime = NumberRange.new(0.3, 0.6),
				rate = 4,
				speed = NumberRange.new(6, 12),
				spread = 180,
				lightEmission = 1,
				enabled = false,
			})
		)
		local shield = Build.part(
			core,
			"Shield",
			Enum.PartType.Ball,
			Vector3.one * 8.6,
			ball.CFrame,
			COLORS.Shield,
			Enum.Material.ForceField
		)
		shield.Transparency = SHIELD_TRANSPARENCY
		core.PrimaryPart = ball
		core:SetAttribute("EnemyId", "nucleo")
		core:SetAttribute("Health", Colossal.CORE_HEALTH)
		core:SetAttribute("MaxHealth", Colossal.CORE_HEALTH)
		core:SetAttribute("Shielded", true)
		core.Parent = coresFolder
		return core
	end

	for index, degrees in { 60, 180, 300 } do
		local angle = math.rad(degrees)
		local direction = Vector3.new(math.sin(angle), 0, -math.cos(angle))
		local hip = direction * 13 + Vector3.new(0, 31, 0)
		local knee = direction * 25 + Vector3.new(0, 33, 0)
		local footFlat = direction * 31

		-- Each foot stands on the real ground (the planet is round and bumpy).
		local groundWorld = findGround(point(footFlat + Vector3.new(0, 12, 0)))
		local groundHeight = if groundWorld then place:PointToObjectSpace(groundWorld).Y else 0
		local foot = footFlat + Vector3.new(0, math.clamp(groundHeight, -6, 6), 0)
		local ankle = foot + Vector3.new(0, 3.4, 0)

		Build.part(legs, "Hip", Enum.PartType.Ball, Vector3.one * 7.6, at(hip), COLORS.BodyDark)
		solid(Build.cylinder(legs, "UpperLeg", point(hip), point(knee), 5, COLORS.Leg))
		Build.part(
			legs,
			"Knee",
			Enum.PartType.Ball,
			Vector3.one * 7,
			at(knee),
			COLORS.Accent,
			Enum.Material.Neon
		)
		solid(Build.cylinder(legs, "LowerLeg", point(knee), point(ankle), 5.6, COLORS.Leg))
		Build.part(legs, "Ankle", Enum.PartType.Ball, Vector3.one * 5.8, at(ankle), COLORS.BodyDark)
		solid(
			Build.part(
				legs,
				"Foot",
				Enum.PartType.Cylinder,
				Vector3.new(3, 12, 12),
				vertical(foot + Vector3.new(0, 1.5, 0)),
				COLORS.Foot
			)
		)
		for toe = -1, 1 do
			local toeDirection = CFrame.Angles(0, toe * 0.6, 0):VectorToWorldSpace(direction)
			Build.part(
				legs,
				"Toe",
				Enum.PartType.Ball,
				Vector3.one * 3.4,
				at(foot + toeDirection * 5.6 + Vector3.new(0, 1.4, 0)),
				COLORS.Cheek
			)
		end

		-- The power core sits on the outside of the shin.
		local shin = (knee - ankle).Unit
		local outward = (direction - shin * direction:Dot(shin)).Unit
		local mount = ankle + (knee - ankle) * 0.14
		outwardCylinder(
			legs,
			"CoreMount",
			mount + outward * 2.2,
			outward,
			Vector3.new(1.4, 6.6, 6.6),
			COLORS.Accent,
			Enum.Material.Neon
		)
		table.insert(cores, makeCore(index, mount + outward * 3.4))
	end

	----------------------------------------------------------------------
	-- The drill: stacked cylinders with neon stripes and spiral blades
	----------------------------------------------------------------------
	local drill = Instance.new("Model")
	drill.Name = "Drill"
	drill.Parent = model

	local hub = Build.part(
		drill,
		"Hub",
		Enum.PartType.Block,
		Vector3.one,
		at(Vector3.new(0, 8, 0)),
		COLORS.Metal
	)
	hub.Transparency = 1
	drill.PrimaryPart = hub

	local segments = {
		{ top = 17, bottom = 11, diameter = 14 },
		{ top = 11, bottom = 5.5, diameter = 11 },
		{ top = 5.5, bottom = 0.5, diameter = 8 },
		{ top = 0.5, bottom = -4, diameter = 5 },
	}
	for index, segment in segments do
		local length = segment.top - segment.bottom
		local middle = (segment.top + segment.bottom) / 2
		local radius = segment.diameter / 2
		local bit = Build.part(
			drill,
			"Bit" .. index,
			Enum.PartType.Cylinder,
			Vector3.new(length, segment.diameter, segment.diameter),
			vertical(Vector3.new(0, middle, 0)),
			COLORS.Metal,
			Enum.Material.Metal
		)
		if index <= 2 then
			solid(bit)
		end
		if index > 1 then
			Build.part(
				drill,
				"Stripe" .. index,
				Enum.PartType.Cylinder,
				Vector3.new(0.9, segment.diameter + 0.8, segment.diameter + 0.8),
				vertical(Vector3.new(0, segment.top, 0)),
				COLORS.Accent,
				Enum.Material.Neon
			)
		end
		for blade = 0, 2 do
			local bladeAngle = blade * (math.pi * 2 / 3) + index * 0.7
			Build.part(
				drill,
				"Blade",
				Enum.PartType.Block,
				Vector3.new(radius * 0.9 + 1.2, length * 0.85, 1.1),
				place
					* CFrame.new(0, middle, 0)
					* CFrame.Angles(0, bladeAngle, 0)
					* CFrame.new(0, 0, -radius)
					* CFrame.Angles(0, 0, math.rad(30)),
				COLORS.MetalDark,
				Enum.Material.Metal
			)
		end
	end
	Build.part(
		drill,
		"Tip",
		Enum.PartType.Ball,
		Vector3.one * 3.4,
		at(Vector3.new(0, -4.6, 0)),
		COLORS.MetalDark,
		Enum.Material.Metal
	)

	-- Dust thrown up around the drill.
	local dustSpot = Build.part(
		model,
		"DustSpot",
		Enum.PartType.Block,
		Vector3.new(14, 1, 14),
		at(Vector3.new(0, 0.5, 0)),
		COLORS.Body
	)
	dustSpot.Transparency = 1
	local dust = {
		Build.particles(dustSpot, "Dust", {
			texture = Build.Textures.Smoke,
			color = ColorSequence.new(Color3.fromRGB(160, 128, 96), Color3.fromRGB(196, 170, 140)),
			size = Build.numbers({ 2, 6, 10 }),
			transparency = Build.numbers({ 0.3, 0.55, 1 }),
			lifetime = NumberRange.new(2, 3.5),
			rate = 22,
			speed = NumberRange.new(6, 12),
			spread = 75,
			acceleration = up * 2,
			drag = 1.5,
			rotSpeed = NumberRange.new(-40, 40),
			enabled = false,
		}),
	}

	return {
		model = model,
		root = root,
		body = body,
		drill = drill,
		cores = cores,
		hatch = hatch,
		smoke = smoke,
		dust = dust,
		thrusters = thrusters,
		sparks = sparks,
	}
end

-- Shows or hides a core's force field (a broken core stays open).
function Colossal.setShielded(core: Model, shielded: boolean)
	if core:GetAttribute("Broken") == true then
		return
	end
	core:SetAttribute("Shielded", shielded)
	local shield = core:FindFirstChild("Shield")
	if shield and shield:IsA("BasePart") then
		shield.Transparency = if shielded then SHIELD_TRANSPARENCY else 1
	end
end

-- A broken core goes dark and sparks.
function Colossal.breakCore(core: Model)
	core:SetAttribute("Broken", true)
	core:SetAttribute("Shielded", false)
	local ball = core:FindFirstChild("Core")
	if ball and ball:IsA("BasePart") then
		ball.Material = Enum.Material.SmoothPlastic
		ball.Color = COLORS.Dark
		for _, child in ball:GetChildren() do
			if child:IsA("PointLight") then
				child.Enabled = false
			elseif child:IsA("ParticleEmitter") then
				child.Enabled = true
			end
		end
	end
	local shield = core:FindFirstChild("Shield")
	if shield and shield:IsA("BasePart") then
		shield.Transparency = 1
	end
end

-- The robot powers down: lights and neon go dark, smoke and dust stop, the
-- body sags forward. It stays in the valley as a landmark.
function Colossal.powerDown(built: Colossal)
	for _, descendant in built.model:GetDescendants() do
		if descendant:IsA("PointLight") then
			descendant.Enabled = false
		elseif descendant:IsA("ParticleEmitter") then
			descendant.Enabled = false
		elseif descendant:IsA("BasePart") and descendant.Material == Enum.Material.Neon then
			descendant.Material = Enum.Material.SmoothPlastic
			descendant.Color = descendant.Color:Lerp(COLORS.Dark, 0.65)
		end
	end
	Build.setEnabled(built.sparks, true)
	local body = built.body
	body:PivotTo(body:GetPivot() * CFrame.new(0, -4, 0) * CFrame.Angles(math.rad(-9), 0, 0))
end

return Colossal
