--!strict
-- Shared helpers for the body builders (see Bodies/init.luau).
--
-- Everything is made of plain parts:
--   * balls: Ball parts; past the 2048-stud part limit, a Ball with a scaled
--     Sphere SpecialMesh (looks only, no collision);
--   * caps: a ball that bulges a little out of a sphere's surface. Seen from
--     outside it is a round patch on the surface, and it has exact sphere
--     collision, so you can walk over it. Patches, crater floors, polar caps,
--     volcanoes and domes are all caps;
--   * ovals: a flattened ellipsoid lying on a surface (streaks, spots);
--   * rings: thin blocks around a circle.
--
-- Directions on a body use its frame: Axis is the north pole, Front the side
-- that faces the Earth (or the parent, for a moon), East = Axis × Front.
-- Latitude/longitude are in degrees; longitude 0 is Front, +90 is East.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))
local Types = require(script.Parent.Parent:WaitForChild("Types"))

local Build = {}

local MAX_PART_SIZE = 2048
local MIN_PART_SIZE = 0.05
local TAU = 2 * math.pi

Build.SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
Build.SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
Build.FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dds"

export type Body = {
	context: Types.BodyContext,
	id: string,
	data: GameData.Body,
	center: Vector3,
	radius: number,
	axis: Vector3,
	front: Vector3,
	east: Vector3,
	rotation: CFrame, -- rotation only: X = East, Y = Axis, Z = Front
	light: Vector3, -- unit: where the sunlight comes from (Lighting's sun direction)
	toSun: Vector3, -- unit: toward the Sun's real position
	parentCenter: Vector3?, -- the planet a moon orbits
	ground: Instance,
	decorations: Instance,
	rng: Random,
	-- Set by the builders:
	visualRadius: number,
	landing: Vector3, -- unit, from the centre
}

-- Colours ------------------------------------------------------------------

function Build.rgb(color: { number }?, fallback: Color3): Color3
	if color and #color >= 3 then
		return Color3.fromRGB(color[1], color[2], color[3])
	end
	return fallback
end

-- factor < 1 darkens, factor > 1 moves toward white.
function Build.shade(color: Color3, factor: number): Color3
	if factor <= 1 then
		return Color3.new(color.R * factor, color.G * factor, color.B * factor)
	end
	return color:Lerp(Color3.new(1, 1, 1), math.clamp(factor - 1, 0, 1))
end

-- Directions -----------------------------------------------------------------

function Build.localDirection(latitude: number, longitude: number): Vector3
	local lat = math.rad(latitude)
	local lon = math.rad(longitude)
	return Vector3.new(math.cos(lat) * math.sin(lon), math.sin(lat), math.cos(lat) * math.cos(lon))
end

-- World direction of a latitude/longitude on a body.
function Build.dir(body: Body, latitude: number, longitude: number): Vector3
	return body.rotation:VectorToWorldSpace(Build.localDirection(latitude, longitude))
end

-- The direction `angle` degrees away from `from`, heading `bearing` degrees
-- clockwise from the body's north (90 = east).
function Build.offset(body: Body, from: Vector3, angle: number, bearing: number): Vector3
	local up = from.Unit
	local north = body.axis - up * body.axis:Dot(up)
	north = if north.Magnitude > 1e-4 then north.Unit else VectorMath.anyPerpendicular(up)
	local east = north:Cross(up)
	local b = math.rad(bearing)
	local heading = north * math.cos(b) + east * math.sin(b)
	local t = math.rad(angle)
	return (up * math.cos(t) + heading * math.sin(t)).Unit
end

-- Direction of travel (a tangent) at `from` toward `bearing`.
function Build.heading(body: Body, from: Vector3, bearing: number): Vector3
	return (Build.offset(body, from, 1, bearing) - from.Unit).Unit
end

-- A direction near `feature`, moved toward the sunlit side until the ground
-- there is lit, for landing spots.
function Build.litNear(body: Body, feature: Vector3, angle: number): Vector3
	local up = feature.Unit
	local toward = body.light - up * body.light:Dot(up)
	toward = if toward.Magnitude > 1e-3 then toward.Unit else VectorMath.anyPerpendicular(up)
	local result = up
	local step = angle
	while step <= 80 do
		local t = math.rad(step)
		result = (up * math.cos(t) + toward * math.sin(t)).Unit
		if result:Dot(body.light) > 0.3 then
			break
		end
		step += 10
	end
	return result
end

-- Random direction that keeps away from the ones already used.
function Build.freeDirection(
	body: Body,
	taken: { Vector3 },
	minAngle: number,
	avoid: ((Vector3) -> boolean)?
): Vector3
	local cosLimit = math.cos(math.rad(minAngle))
	local candidate = body.rng:NextUnitVector()
	for _ = 1, 30 do
		local ok = not (avoid and avoid(candidate))
		if ok then
			for _, other in taken do
				if other:Dot(candidate) > cosLimit then
					ok = false
					break
				end
			end
		end
		if ok then
			break
		end
		candidate = body.rng:NextUnitVector()
	end
	table.insert(taken, candidate)
	return candidate
end

-- Longitude (degrees) where the sunlight falls straight down.
function Build.sunLongitude(body: Body): number
	return math.deg(math.atan2(body.light:Dot(body.east), body.light:Dot(body.front)))
end

-- Parts ----------------------------------------------------------------------

local function clampSize(size: Vector3): Vector3
	return Vector3.new(
		math.clamp(size.X, MIN_PART_SIZE, MAX_PART_SIZE),
		math.clamp(size.Y, MIN_PART_SIZE, MAX_PART_SIZE),
		math.clamp(size.Z, MIN_PART_SIZE, MAX_PART_SIZE)
	)
end

-- An anchored part. `solid` parts collide and are seen by raycasts (ground);
-- the others are pure decoration.
function Build.part(
	parent: Instance,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	solid: boolean?
): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = clampSize(size)
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = solid == true
	part.CanQuery = solid == true
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- A ball. Balls wider than the part limit use a scaled mesh (no collision).
function Build.ball(
	parent: Instance,
	center: Vector3,
	radius: number,
	color: Color3,
	material: Enum.Material?,
	solid: boolean?
): Part
	local diameter = radius * 2
	if diameter <= MAX_PART_SIZE then
		return Build.part(
			parent,
			Enum.PartType.Ball,
			Vector3.one * diameter,
			CFrame.new(center),
			color,
			material,
			solid
		)
	end
	local part = Build.part(
		parent,
		Enum.PartType.Ball,
		Vector3.one * MAX_PART_SIZE,
		CFrame.new(center),
		color,
		material,
		false
	)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.one * (diameter / MAX_PART_SIZE)
	mesh.Parent = part
	return part
end

-- An ellipsoid (a block with a sphere mesh). Looks only: no collision.
function Build.ellipsoid(
	parent: Instance,
	cframe: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local partSize = clampSize(size)
	local part = Build.part(parent, Enum.PartType.Block, partSize, cframe, color, material, false)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(size.X / partSize.X, size.Y / partSize.Y, size.Z / partSize.Z)
	mesh.Parent = part
	return part
end

-- Caps -------------------------------------------------------------------------

-- Geometry of a cap on a sphere of radius R: a ball that pokes `height` studs
-- out over a round patch of radius `baseRadius`. Returns how far the ball's
-- centre is from the sphere's centre, and the ball's radius.
function Build.capGeometry(
	sphereRadius: number,
	baseRadius: number,
	height: number
): (number, number)
	local r = sphereRadius
	local a = math.clamp(baseRadius, 0.05, r * 0.999)
	local z0 = math.sqrt(r * r - a * a)
	local top = r + math.max(height, 0.02)
	local offset = (top * top - r * r) / (2 * (top - z0))
	return offset, top - offset
end

function Build.capOn(
	parent: Instance,
	sphereCenter: Vector3,
	sphereRadius: number,
	direction: Vector3,
	baseRadius: number,
	height: number,
	color: Color3,
	material: Enum.Material?,
	solid: boolean?
): Part
	local offset, radius = Build.capGeometry(sphereRadius, baseRadius, height)
	return Build.ball(
		parent,
		sphereCenter + direction.Unit * offset,
		radius,
		color,
		material,
		solid
	)
end

-- A patch on the body's surface. Raised patches are solid ground you can walk
-- on; very flat ones are decoration.
function Build.patch(
	body: Body,
	direction: Vector3,
	baseRadius: number,
	height: number,
	color: Color3,
	material: Enum.Material?
): Part
	local solid = height >= 0.25
	local parent = if solid then body.ground else body.decorations
	return Build.capOn(
		parent,
		body.center,
		body.radius,
		direction,
		baseRadius,
		height,
		color,
		material,
		solid
	)
end

-- An oval lying on a sphere, its long axis along `along` (a tangent).
function Build.oval(
	parent: Instance,
	sphereCenter: Vector3,
	sphereRadius: number,
	direction: Vector3,
	along: Vector3,
	halfLength: number,
	halfWidth: number,
	height: number,
	color: Color3,
	material: Enum.Material?
): Part
	local up = direction.Unit
	local tangent = VectorMath.tangent(along, up)
	local reach = math.max(halfLength, halfWidth)
	-- Buried deep enough that its rim stays under the curved surface.
	local halfHeight = height + reach * reach / (2 * sphereRadius) + math.max(0.15, reach * 0.02)
	local center = sphereCenter + up * (sphereRadius + height - halfHeight)
	local cframe = CFrame.fromMatrix(center, tangent, up)
	return Build.ellipsoid(
		parent,
		cframe,
		Vector3.new(halfLength * 2, halfHeight * 2, halfWidth * 2),
		color,
		material
	)
end

-- Centre and radius of a ball part (caps can sit on other caps).
function Build.sphereOf(part: BasePart): (Vector3, number)
	local radius = part.Size.X / 2
	local mesh = part:FindFirstChildWhichIsA("SpecialMesh")
	if mesh then
		radius *= mesh.Scale.X
	end
	return part.Position, radius
end

-- The walkable ball of a body.
function Build.surface(body: Body, fallback: Color3, material: Enum.Material): Part
	local color = Build.rgb(body.data.colors.surface, fallback)
	local part = Build.ball(body.ground, body.center, body.radius, color, material, true)
	part.Name = "Surface"
	part.CastShadow = true
	return part
end

-- A crater on the body. Small ones are a dark floor in a lighter ring; big
-- ones get a floor, a bumpy rim and sometimes a central peak. Returns the
-- floor, so more caps can sit on it.
function Build.crater(
	body: Body,
	direction: Vector3,
	radius: number,
	floor: Color3,
	rim: Color3,
	material: Enum.Material?
): Part
	local up = direction.Unit
	if radius < 5 then
		local ring = Build.patch(body, up, radius * 1.3, 0.6, rim, material)
		local center, size = Build.sphereOf(ring)
		return Build.capOn(body.ground, center, size, up, radius, 0.15, floor, material, true)
	end
	local bottom = Build.patch(body, up, radius, 0.45, floor, material)
	local bumps = math.clamp(math.floor(radius * 1.1), 8, 14)
	local bumpRadius = math.max(1, radius * 0.24)
	local ringAngle = (radius * 1.05) / body.radius
	local north = Build.heading(body, up, 0)
	local east = north:Cross(up)
	for index = 1, bumps do
		local angle = index / bumps * TAU + body.rng:NextNumber(-0.15, 0.15)
		local heading = north * math.cos(angle) + east * math.sin(angle)
		local bumpDirection = (up * math.cos(ringAngle) + heading * math.sin(ringAngle)).Unit
		local size = bumpRadius * body.rng:NextNumber(0.8, 1.2)
		Build.ball(
			body.ground,
			body.center + bumpDirection * (body.radius - size * 0.35),
			size,
			rim,
			material,
			true
		)
	end
	if radius >= 8 then
		local center, size = Build.sphereOf(bottom)
		Build.capOn(body.ground, center, size, up, radius * 0.18, 1.2, rim, material, true)
	end
	return bottom
end

-- Random craters all over a body, keeping clear of the `taken` directions
-- (and of the places `avoid` says no to).
function Build.craters(
	body: Body,
	taken: { Vector3 },
	count: number,
	minRadius: number,
	maxRadius: number,
	floor: Color3,
	rim: Color3,
	material: Enum.Material?,
	avoid: ((Vector3) -> boolean)?
)
	for _ = 1, count do
		-- Many small craters, a few big ones.
		local radius = minRadius + (maxRadius - minRadius) * body.rng:NextNumber() ^ 2.2
		local spacing = math.deg(radius * 2.4 / body.radius)
		local direction = Build.freeDirection(body, taken, spacing, avoid)
		Build.crater(
			body,
			direction,
			radius,
			Build.shade(floor, body.rng:NextNumber(0.9, 1.08)),
			rim,
			material
		)
	end
end

-- Bright streaks around a crater (like Tycho on the Moon).
function Build.rays(
	body: Body,
	direction: Vector3,
	craterRadius: number,
	count: number,
	length: number,
	color: Color3
)
	for index = 1, count do
		local bearing = index / count * 360 + body.rng:NextNumber(-12, 12)
		local rayLength = length * body.rng:NextNumber(0.6, 1)
		local middle = Build.offset(
			body,
			direction,
			math.deg((craterRadius + rayLength / 2) / body.radius),
			bearing
		)
		local along = Build.heading(body, middle, bearing)
		Build.oval(
			body.decorations,
			body.center,
			body.radius,
			middle,
			along,
			rayLength / 2,
			math.max(0.6, craterRadius * 0.22),
			0.1,
			color
		)
	end
end

-- A boulder half buried in a sphere.
function Build.rock(
	parent: Instance,
	sphereCenter: Vector3,
	sphereRadius: number,
	direction: Vector3,
	size: number,
	color: Color3,
	material: Enum.Material?,
	rng: Random
): Part
	local up = direction.Unit
	local solid = size >= 1.5
	local part: Part
	if rng:NextNumber() < 0.4 then
		part = Build.ball(
			parent,
			sphereCenter + up * (sphereRadius + size * 0.15),
			size / 2,
			color,
			material,
			solid
		)
	else
		local spin = CFrame.fromAxisAngle(up, rng:NextNumber(0, TAU))
		local look = spin:VectorToWorldSpace(VectorMath.anyPerpendicular(up))
		local cframe = VectorMath.lookAlong(
			sphereCenter + up * (sphereRadius + size * 0.2),
			look,
			up
		) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), 0, rng:NextNumber(-0.4, 0.4))
		local dimensions =
			Vector3.new(size, size * rng:NextNumber(0.5, 0.8), size * rng:NextNumber(0.65, 1))
		part = Build.part(parent, Enum.PartType.Block, dimensions, cframe, color, material, solid)
	end
	part.CastShadow = true
	return part
end

-- Scatters boulders around a spot.
function Build.rocks(
	body: Body,
	around: Vector3,
	count: number,
	spread: number,
	minSize: number,
	maxSize: number,
	color: Color3,
	material: Enum.Material?
)
	for _ = 1, count do
		local direction =
			Build.offset(body, around, body.rng:NextNumber(1, spread), body.rng:NextNumber(0, 360))
		local tint = Build.shade(color, body.rng:NextNumber(0.85, 1.12))
		local size = body.rng:NextNumber(minSize, maxSize)
		Build.rock(
			if size >= 1.5 then body.ground else body.decorations,
			body.center,
			body.radius,
			direction,
			size,
			tint,
			material,
			body.rng
		)
	end
end

-- Thin blocks around a circle, in the plane whose normal is rotation's Y.
function Build.ring(
	parent: Instance,
	center: Vector3,
	rotation: CFrame,
	inner: number,
	outer: number,
	segments: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
)
	local width = outer - inner
	local middle = (inner + outer) / 2
	local length = 2 * outer * math.tan(math.pi / segments)
	local base = CFrame.new(center) * rotation
	for index = 0, segments - 1 do
		local cframe = base * CFrame.Angles(0, index / segments * TAU, 0) * CFrame.new(middle, 0, 0)
		local part = Build.part(
			parent,
			Enum.PartType.Block,
			Vector3.new(width, thickness, length),
			cframe,
			color,
			material,
			false
		)
		part.Transparency = transparency or 0
	end
end

-- A line of thin slabs following the surface (cracks, grooves, stripes).
function Build.line(
	body: Body,
	start: Vector3,
	bearing: number,
	length: number,
	width: number,
	color: Color3,
	wobble: number,
	material: Enum.Material?
)
	local segment = math.min(8, body.radius * 0.15)
	local steps = math.max(1, math.floor(length / segment))
	local position = start.Unit
	local heading = bearing
	local stepAngle = math.deg(segment / body.radius)
	for _ = 1, steps do
		local nextPosition = Build.offset(body, position, stepAngle, heading)
		local middle = (position + nextPosition).Unit
		local along = (nextPosition - position).Unit
		local cframe = CFrame.fromMatrix(body.center + middle * (body.radius + 0.06), along, middle)
		Build.part(
			body.decorations,
			Enum.PartType.Block,
			Vector3.new(segment + width * 0.5, 0.5, width),
			cframe,
			color,
			material,
			false
		)
		-- The bearing is measured from the local north at each step.
		position = nextPosition
		heading += body.rng:NextNumber(-wobble, wobble)
	end
end

-- Effects ----------------------------------------------------------------------

-- An invisible anchor part to hang attachments, emitters and beams on.
function Build.anchor(parent: Instance, position: Vector3, name: string): Part
	local part = Build.part(
		parent,
		Enum.PartType.Block,
		Vector3.one,
		CFrame.new(position),
		Color3.new(1, 1, 1)
	)
	part.Transparency = 1
	part.Name = name
	return part
end

-- An attachment at a world point whose Up (and emission "Top") points along
-- `up` and whose Axis (X, used by beam curves) points along `axis`.
function Build.attachment(
	anchor: BasePart,
	position: Vector3,
	up: Vector3,
	axis: Vector3?
): Attachment
	local unitUp = up.Unit
	local x = if axis then VectorMath.tangent(axis, unitUp) else VectorMath.anyPerpendicular(unitUp)
	local attachment = Instance.new("Attachment")
	attachment.CFrame = anchor.CFrame:ToObjectSpace(CFrame.fromMatrix(position, x, unitUp))
	attachment.Parent = anchor
	return attachment
end

export type EmitterOptions = {
	texture: string?,
	color: ColorSequence,
	size: NumberSequence,
	transparency: NumberSequence,
	lifetime: NumberRange,
	rate: number,
	speed: NumberRange,
	spread: Vector2?,
	acceleration: Vector3?,
	drag: number?,
	lightEmission: number?,
	lightInfluence: number?,
	rotSpeed: NumberRange?,
	lockedToPart: boolean?,
}

function Build.emitter(parent: Instance, options: EmitterOptions): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = options.texture or Build.SPARKLE_TEXTURE
	emitter.Color = options.color
	emitter.Size = options.size
	emitter.Transparency = options.transparency
	emitter.Lifetime = options.lifetime
	emitter.Rate = options.rate
	emitter.Speed = options.speed
	emitter.SpreadAngle = options.spread or Vector2.new(10, 10)
	emitter.Acceleration = options.acceleration or Vector3.zero
	emitter.Drag = options.drag or 0
	emitter.LightEmission = options.lightEmission or 0
	emitter.LightInfluence = options.lightInfluence or 0
	emitter.RotSpeed = options.rotSpeed or NumberRange.new(0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.LockedToPart = options.lockedToPart == true
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Parent = parent
	return emitter
end

function Build.beam(
	parent: Instance,
	from: Attachment,
	to: Attachment,
	color: ColorSequence,
	transparency: NumberSequence,
	width0: number,
	width1: number,
	curve0: number?,
	curve1: number?
): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.Color = color
	beam.Transparency = transparency
	beam.Width0 = width0
	beam.Width1 = width1
	beam.CurveSize0 = curve0 or 0
	beam.CurveSize1 = curve1 or 0
	beam.Segments = 20
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Parent = parent
	return beam
end

-- Plume of a volcano or geyser at a spot on the surface: particles shoot up
-- and fall back, pulled toward the body (`pull` studs/s²).
function Build.plume(
	body: Body,
	anchor: BasePart,
	direction: Vector3,
	speed: number,
	pull: number,
	color: ColorSequence,
	size: NumberSequence,
	rate: number,
	sideways: Vector3?
): ParticleEmitter
	local up = direction.Unit
	local attachment = Build.attachment(anchor, body.center + up * (body.radius + 0.5), up)
	local flight = 2 * speed / math.max(pull, 1)
	return Build.emitter(attachment, {
		texture = Build.SMOKE_TEXTURE,
		color = color,
		size = size,
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.7, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(flight * 0.75, flight),
		rate = rate,
		speed = NumberRange.new(speed * 0.8, speed),
		spread = Vector2.new(14, 14),
		acceleration = -up * pull + (sideways or Vector3.zero),
		lightEmission = 0.2,
		lightInfluence = 0.6,
		rotSpeed = NumberRange.new(-30, 30),
	})
end

-- Animation hints for the client sky (Sky/SkyAnimator): a slow spin around
-- an axis, or a gentle transparency pulse.
function Build.spin(part: BasePart, axis: Vector3, center: Vector3, speed: number)
	part:SetAttribute("SkySpin", speed)
	part:SetAttribute("SkySpinAxis", axis.Unit)
	part:SetAttribute("SkySpinCenter", center)
end

function Build.pulse(part: BasePart, speed: number, low: number, high: number)
	part:SetAttribute("SkyPulse", speed)
	part:SetAttribute("SkyPulseMin", low)
	part:SetAttribute("SkyPulseMax", high)
end

-- Viewpoint ----------------------------------------------------------------------

-- A small floating glass platform for bodies you cannot land on (the Sun and
-- the giant planets). Its floor is the part Ground.Mirante.
function Build.viewpoint(body: Body, direction: Vector3, distance: number, accent: Color3): Part
	local up = direction.Unit
	local position = body.center + up * distance
	local side = VectorMath.anyPerpendicular(up)
	-- A cylinder's axis is its X, so X points up.
	local cframe = CFrame.fromMatrix(position, up, side)
	local floor = Build.part(
		body.ground,
		Enum.PartType.Cylinder,
		Vector3.new(1.2, 24, 24),
		cframe,
		Color3.fromRGB(200, 230, 255),
		Enum.Material.Glass,
		true
	)
	floor.Name = "Mirante"
	floor.Transparency = 0.35
	local rim = Build.part(
		body.decorations,
		Enum.PartType.Cylinder,
		Vector3.new(0.8, 25.6, 25.6),
		cframe * CFrame.new(-0.35, 0, 0),
		accent,
		Enum.Material.Neon
	)
	rim.Name = "MiranteRim"

	-- A low glass railing, so nobody walks off by accident.
	local railing = 14
	for index = 0, railing - 1 do
		local angle = index / railing * TAU
		local outward = CFrame.fromAxisAngle(up, angle):VectorToWorldSpace(side)
		local postCFrame =
			CFrame.fromMatrix(position + outward * 11.6 + up * 1.9, outward:Cross(up), up)
		local rail = Build.part(
			body.ground,
			Enum.PartType.Block,
			Vector3.new(5.4, 2.6, 0.4),
			postCFrame,
			Color3.fromRGB(200, 230, 255),
			Enum.Material.Glass,
			true
		)
		rail.Transparency = 0.6
		if index % 2 == 0 then
			Build.ball(
				body.decorations,
				position + outward * 11.6 + up * 3.5,
				0.45,
				accent,
				Enum.Material.Neon
			)
		end
	end

	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.Size = UDim2.fromOffset(260, 50)
	sign.StudsOffsetWorldSpace = up * 9
	sign.MaxDistance = 400
	sign.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = if body.id == "sun" then "Mirante do Sol" else `Mirante de {body.data.name}`
	label.Parent = sign
	sign.Parent = floor
	return floor
end

return Build
