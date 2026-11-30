--!strict
-- Small helpers to build robots, props and effects out of plain parts and
-- built-in particle textures (no meshes or images from the catalogue).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VectorMath = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("VectorMath")
)

local Build = {}

-- Particle textures that ship with Roblox.
Build.Textures = table.freeze({
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Fire = "rbxasset://textures/particles/fire_main.dds",
})

-- An anchored decoration part: no collisions, touches, rays or shadows.
-- Turn CanCollide / CanQuery / CastShadow on afterwards where needed.
function Build.part(
	parent: Instance,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- A CFrame at `position` whose X axis points along `axis` (Roblox cylinders
-- run along their X axis).
function Build.alongX(position: Vector3, axis: Vector3): CFrame
	local x = axis.Unit
	local y = VectorMath.anyPerpendicular(x)
	return CFrame.fromMatrix(position, x, y, x:Cross(y))
end

-- A cylinder from world point `a` to world point `b`.
function Build.cylinder(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?
): Part
	local axis = b - a
	local length = math.max(axis.Magnitude, 0.05)
	local direction = if axis.Magnitude > 1e-4 then axis else Vector3.yAxis
	return Build.part(
		parent,
		name,
		Enum.PartType.Cylinder,
		Vector3.new(length, diameter, diameter),
		Build.alongX((a + b) / 2, direction),
		color,
		material
	)
end

function Build.light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

-- Welds `part` to `to` where it is now (for unanchored assemblies).
function Build.weld(part: BasePart, to: BasePart): WeldConstraint
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = part
	weld.Parent = part
	return weld
end

export type ParticleOptions = {
	texture: string?,
	color: ColorSequence,
	size: NumberSequence,
	transparency: NumberSequence?,
	lifetime: NumberRange,
	rate: number,
	speed: NumberRange,
	spread: number?, -- degrees, on both axes
	acceleration: Vector3?, -- world space
	drag: number?,
	lightEmission: number?,
	rotSpeed: NumberRange?,
	direction: Enum.NormalId?,
	enabled: boolean?,
}

function Build.particles(parent: Instance, name: string, options: ParticleOptions): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = options.texture or Build.Textures.Sparkle
	emitter.Color = options.color
	emitter.Size = options.size
	emitter.Transparency = options.transparency or NumberSequence.new(0, 1)
	emitter.Lifetime = options.lifetime
	emitter.Rate = options.rate
	emitter.Speed = options.speed
	local spread = options.spread or 0
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Acceleration = options.acceleration or Vector3.zero
	emitter.Drag = options.drag or 0
	emitter.LightEmission = options.lightEmission or 0
	emitter.RotSpeed = options.rotSpeed or NumberRange.new(0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.EmissionDirection = options.direction or Enum.NormalId.Top
	emitter.Enabled = if options.enabled == nil then true else options.enabled
	emitter.Parent = parent
	return emitter
end

-- A number sequence through several values spread evenly over 0..1.
function Build.numbers(values: { number }): NumberSequence
	if #values == 1 then
		return NumberSequence.new(values[1])
	end
	local keypoints = {}
	for index, value in values do
		table.insert(keypoints, NumberSequenceKeypoint.new((index - 1) / (#values - 1), value))
	end
	return NumberSequence.new(keypoints)
end

-- Turns a list of emitters on or off.
function Build.setEnabled(emitters: { ParticleEmitter }, enabled: boolean)
	for _, emitter in emitters do
		emitter.Enabled = enabled
	end
end

return Build
