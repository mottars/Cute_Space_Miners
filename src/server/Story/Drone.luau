--!strict
-- A small flying alien drone: a round pastel body with one big glowing eye,
-- pink cheeks, a propeller hat and an antenna. Unanchored and server-owned;
-- EnemySystem flies it by moving the targets of its AlignPosition and
-- AlignOrientation (Workspace.Gravity is 0, so it never falls or drifts).
--
-- Clients animate it locally (Controllers/EnemyController): the propeller
-- spins through the "PropellerMotor" Motor6D and the "Eye" glows brighter
-- when the State attribute is "charge".

local Build = require(script.Parent:WaitForChild("Build"))

local Drone = {}

Drone.MAX_HEALTH = 30

export type Drone = {
	model: Model,
	body: BasePart,
	alignPosition: AlignPosition,
	alignOrientation: AlignOrientation,
}

local PALETTE = {
	Color3.fromRGB(176, 236, 214), -- mint
	Color3.fromRGB(206, 190, 255), -- lilac
	Color3.fromRGB(255, 206, 228), -- pink
	Color3.fromRGB(190, 222, 255), -- sky
}

local ACCENT = Color3.fromRGB(196, 92, 255)
local EYE = Color3.fromRGB(255, 96, 210)

-- Builds a drone whose body sits at `cframe` (UpVector away from the planet,
-- LookVector where the eye looks). The model is not parented.
function Drone.build(cframe: CFrame): Drone
	local model = Instance.new("Model")
	model.Name = "Drone"

	local body = Build.part(
		model,
		"Body",
		Enum.PartType.Ball,
		Vector3.one * 3.4,
		cframe,
		PALETTE[math.random(1, #PALETTE)]
	)
	body.Anchored = false
	body.CanQuery = true
	model.PrimaryPart = body

	-- A piece welded to `to` at an offset from the body's centre.
	local function piece(
		name: string,
		shape: Enum.PartType,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		to: BasePart?
	): Part
		local part = Build.part(model, name, shape, size, cframe * offset, color, material)
		part.Anchored = false
		part.Massless = true
		Build.weld(part, to or body)
		return part
	end

	piece(
		"Belt",
		Enum.PartType.Cylinder,
		Vector3.new(0.45, 3.56, 3.56),
		CFrame.Angles(0, 0, math.pi / 2),
		ACCENT,
		Enum.Material.Neon
	)
	piece(
		"EyeWhite",
		Enum.PartType.Ball,
		Vector3.one * 1.9,
		CFrame.new(0, 0.2, -1.05),
		Color3.fromRGB(252, 248, 255)
	)
	local eye = piece(
		"Eye",
		Enum.PartType.Ball,
		Vector3.one * 1.1,
		CFrame.new(0, 0.2, -1.62),
		EYE,
		Enum.Material.Neon
	)
	local eyeLight = Build.light(eye, EYE, 8, 1.5)
	eyeLight.Name = "EyeLight"
	piece(
		"Pupil",
		Enum.PartType.Ball,
		Vector3.one * 0.5,
		CFrame.new(0, 0.2, -2.12),
		Color3.fromRGB(44, 20, 66)
	)
	for _, side in { -1, 1 } do
		piece(
			"Cheek",
			Enum.PartType.Ball,
			Vector3.one * 0.5,
			CFrame.new(0.82 * side, -0.3, -1.4),
			Color3.fromRGB(255, 160, 210)
		)
	end

	-- Antenna with a glowing tip.
	local antennaBase = cframe:PointToWorldSpace(Vector3.new(0.55, 1.45, 0.35))
	local antennaTop = cframe:PointToWorldSpace(Vector3.new(0.95, 2.6, 0.55))
	local antenna = Build.cylinder(
		model,
		"Antenna",
		antennaBase,
		antennaTop,
		0.18,
		Color3.fromRGB(200, 200, 220)
	)
	antenna.Anchored = false
	antenna.Massless = true
	Build.weld(antenna, body)
	piece(
		"AntennaTip",
		Enum.PartType.Ball,
		Vector3.one * 0.5,
		CFrame.new(0.97, 2.7, 0.56),
		ACCENT,
		Enum.Material.Neon
	)

	-- Propeller hat: the blades hang on a Motor6D so clients can spin them.
	piece(
		"Mast",
		Enum.PartType.Cylinder,
		Vector3.new(0.6, 0.35, 0.35),
		CFrame.new(0, 1.9, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(200, 200, 220)
	)
	local propellerOffset = CFrame.new(0, 2.25, 0)
	local blade = Build.part(
		model,
		"Propeller",
		Enum.PartType.Block,
		Vector3.new(3.4, 0.12, 0.5),
		cframe * propellerOffset,
		Color3.fromRGB(255, 255, 255)
	)
	blade.Anchored = false
	blade.Massless = true
	local motor = Instance.new("Motor6D")
	motor.Name = "PropellerMotor"
	motor.Part0 = body
	motor.Part1 = blade
	motor.C0 = propellerOffset
	motor.C1 = CFrame.identity
	motor.Parent = body
	piece(
		"Propeller2",
		Enum.PartType.Block,
		Vector3.new(0.5, 0.12, 3.4),
		propellerOffset,
		Color3.fromRGB(255, 236, 140),
		nil,
		blade
	)
	piece(
		"PropellerHub",
		Enum.PartType.Ball,
		Vector3.one * 0.55,
		propellerOffset * CFrame.new(0, 0.05, 0),
		ACCENT,
		Enum.Material.Neon,
		blade
	)

	-- The zapper underneath.
	piece(
		"Zapper",
		Enum.PartType.Cylinder,
		Vector3.new(0.6, 0.5, 0.5),
		CFrame.new(0, -1.75, -0.35) * CFrame.Angles(0, 0, math.pi / 2),
		ACCENT,
		Enum.Material.Neon
	)

	-- Flying: hold a position and an orientation (targets set by EnemySystem).
	local attachment = Instance.new("Attachment")
	attachment.Name = "Align"
	attachment.Parent = body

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

	model:SetAttribute("EnemyId", "drone")
	model:SetAttribute("Health", Drone.MAX_HEALTH)
	model:SetAttribute("MaxHealth", Drone.MAX_HEALTH)
	model:SetAttribute("State", "patrol")

	return {
		model = model,
		body = body,
		alignPosition = alignPosition,
		alignOrientation = alignOrientation,
	}
end

return Drone
