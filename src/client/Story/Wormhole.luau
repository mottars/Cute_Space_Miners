--!strict
-- The wormhole in the sky, drawn on this client: glowing purple and pink
-- rings that swirl around a dark middle, beams curling inward and sparkles.
-- The ring lies across the CFrame's UpVector (the side that faces down,
-- toward the village).
--
-- Wormhole.open(cframe, radius, elapsed), Wormhole.close(elapsed),
-- Wormhole.update(dt)

local Effects = require(script.Parent:WaitForChild("Effects"))

local OPEN_TIME = 2.5
local CLOSE_TIME = 2
local MIN_SCALE = 0.05

type Ring = {
	model: Model,
	speed: number,
	angle: number,
}

type Hole = {
	model: Model,
	cframe: CFrame,
	rings: { Ring },
	startScale: number,
	targetScale: number,
	scaleStart: number,
	scaleTime: number,
	closing: boolean,
}

local Wormhole = {}

local current: Hole? = nil

local function part(
	parent: Instance,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3
): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Shape = shape
	piece.Size = size
	piece.CFrame = cframe
	piece.Color = color
	piece.Material = Enum.Material.Neon
	piece.Anchored = true
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.CastShadow = false
	piece.Parent = parent
	return piece
end

-- A ring of cylinder segments around the CFrame's UpVector.
local function ring(
	parent: Instance,
	cframe: CFrame,
	radius: number,
	thickness: number,
	color: Color3,
	count: number
): Model
	local model = Instance.new("Model")
	model.Name = "Ring"
	local length = 2 * math.pi * radius / count + thickness * 0.5
	for index = 1, count do
		local angle = index / count * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local segment = part(
			model,
			"Segment",
			Enum.PartType.Cylinder,
			Vector3.new(length, thickness, thickness),
			cframe * CFrame.fromMatrix(offset, tangent, Vector3.yAxis),
			color
		)
		if index % math.max(1, math.floor(count / 6)) == 0 then
			local sparkles = Instance.new("ParticleEmitter")
			sparkles.Texture = Effects.Textures.Sparkle
			sparkles.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
			sparkles.LightEmission = 1
			sparkles.Lifetime = NumberRange.new(1, 2)
			sparkles.Rate = 6
			sparkles.Speed = NumberRange.new(2, 6)
			sparkles.SpreadAngle = Vector2.new(180, 180)
			sparkles.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, thickness * 0.6),
				NumberSequenceKeypoint.new(1, 0),
			})
			sparkles.Parent = segment
		end
	end
	model.WorldPivot = cframe
	model.Parent = parent
	return model
end

local function build(cframe: CFrame, radius: number): Hole
	local model = Instance.new("Model")
	model.Name = "Wormhole"
	local flat = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder lying across UpVector

	local middle = part(
		model,
		"Middle",
		Enum.PartType.Cylinder,
		Vector3.new(0.6, radius * 1.9, radius * 1.9),
		cframe * flat,
		Color3.fromRGB(36, 10, 64)
	)
	middle.Material = Enum.Material.SmoothPlastic
	middle.Transparency = 0.05
	model.PrimaryPart = middle
	local glow = part(
		model,
		"Glow",
		Enum.PartType.Cylinder,
		Vector3.new(0.4, radius * 2.35, radius * 2.35),
		cframe * CFrame.new(0, 0.4, 0) * flat,
		Color3.fromRGB(150, 60, 230)
	)
	glow.Transparency = 0.55
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(196, 92, 255)
	light.Range = 60
	light.Brightness = 4
	light.Parent = middle

	local rings: { Ring } = {
		{
			model = ring(model, cframe, radius, radius * 0.16, Color3.fromRGB(196, 92, 255), 36),
			speed = 0.35,
			angle = 0,
		},
		{
			model = ring(
				model,
				cframe * CFrame.new(0, -0.5, 0),
				radius * 0.72,
				radius * 0.09,
				Color3.fromRGB(255, 130, 220),
				28
			),
			speed = -0.7,
			angle = 0,
		},
		{
			model = ring(
				model,
				cframe * CFrame.new(0, -1, 0),
				radius * 0.45,
				radius * 0.07,
				Color3.fromRGB(140, 200, 255),
				20
			),
			speed = 1.2,
			angle = 0,
		},
	}

	-- Spiral arms: beams curling from the rim to the middle.
	local center = Instance.new("Attachment")
	center.Name = "Center"
	center.Parent = middle
	for index = 1, 6 do
		local angle = index / 6 * math.pi * 2
		local rim = Instance.new("Attachment")
		rim.Name = "Rim"
		rim.Parent = middle
		rim.WorldPosition = (cframe * CFrame.new(
			math.cos(angle) * radius,
			-0.8,
			math.sin(angle) * radius
		)).Position
		local beam = Instance.new("Beam")
		beam.Attachment0 = rim
		beam.Attachment1 = center
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 150, 230), Color3.fromRGB(120, 60, 220))
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Segments = 16
		beam.Width0 = radius * 0.14
		beam.Width1 = radius * 0.02
		beam.CurveSize0 = radius * 0.55
		beam.CurveSize1 = -radius * 0.2
		beam.Transparency = NumberSequence.new(0.15, 0.6)
		beam.Parent = middle
	end

	model.WorldPivot = cframe
	model.Parent = Effects.folder()
	return {
		model = model,
		cframe = cframe,
		rings = rings,
		startScale = MIN_SCALE,
		targetScale = 1,
		scaleStart = os.clock(),
		scaleTime = OPEN_TIME,
		closing = false,
	}
end

local function setScale(hole: Hole, scale: number)
	if math.abs(hole.model:GetScale() - scale) > 1e-3 then
		hole.model:ScaleTo(math.max(scale, MIN_SCALE))
	end
end

-- Opens (or keeps open) the wormhole. `elapsed` is how long ago it opened,
-- so a player who joins later sees it already wide open.
function Wormhole.open(cframe: CFrame, radius: number, elapsed: number)
	local hole = current
	if hole and not hole.closing and hole.cframe == cframe then
		return
	end
	if hole then
		hole.model:Destroy()
	end
	local fresh = build(cframe, radius)
	local progress = math.clamp(elapsed / OPEN_TIME, 0, 1)
	fresh.scaleStart = os.clock() - progress * OPEN_TIME
	setScale(fresh, MIN_SCALE)
	current = fresh
end

-- Shrinks the wormhole away.
function Wormhole.close(elapsed: number)
	local hole = current
	if not hole or hole.closing then
		return
	end
	if elapsed >= CLOSE_TIME then
		hole.model:Destroy()
		current = nil
		return
	end
	hole.closing = true
	hole.startScale = hole.model:GetScale()
	hole.targetScale = MIN_SCALE
	hole.scaleStart = os.clock() - elapsed
	hole.scaleTime = CLOSE_TIME
end

function Wormhole.isOpen(): boolean
	local hole = current
	return hole ~= nil and not hole.closing
end

function Wormhole.update(dt: number)
	local hole = current
	if not hole then
		return
	end
	if not hole.model.Parent then
		current = nil
		return
	end
	local alpha = math.clamp((os.clock() - hole.scaleStart) / hole.scaleTime, 0, 1)
	local eased = if hole.closing then alpha * alpha else 1 - (1 - alpha) ^ 3
	local scale = hole.startScale + (hole.targetScale - hole.startScale) * eased
	setScale(hole, scale)
	if hole.closing and alpha >= 1 then
		hole.model:Destroy()
		current = nil
		return
	end
	for _, spinning in hole.rings do
		spinning.angle = (spinning.angle + spinning.speed * dt * (if hole.closing then 3 else 1))
			% (math.pi * 2)
		local pivot = spinning.model:GetPivot()
		spinning.model:PivotTo(
			CFrame.new(pivot.Position) * hole.cframe.Rotation * CFrame.Angles(0, spinning.angle, 0)
		)
	end
end

return Wormhole
