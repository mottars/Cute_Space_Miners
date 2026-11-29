--!strict
-- Planet gravity, in the spirit of Mario Galaxy and Outer Wilds.
--
-- Workspace.Gravity is set to 0, and every celestial body tagged
-- "GravityBody" pulls things toward its own centre instead. The pull is
-- `SurfaceGravity` at the surface and falls off with the square of the
-- distance. It fades out smoothly near `InfluenceRadius` so it never jumps.
--
-- A body is a ball-shaped BasePart with two number attributes:
--   SurfaceGravity  (studs/s² at the surface)
--   InfluenceRadius (studs from the centre where the pull reaches zero)

local CollectionService = game:GetService("CollectionService")

local Gravity = {}

Gravity.TAG = "GravityBody"

-- The last 20% of the influence radius fades the pull out to zero.
local FADE_FRACTION = 0.2

local bodies: { BasePart } = {}
local initialized = false

local function addBody(instance: Instance)
	if instance:IsA("BasePart") and not table.find(bodies, instance) then
		table.insert(bodies, instance)
	end
end

local function removeBody(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local index = table.find(bodies, instance)
	if index then
		table.remove(bodies, index)
	end
end

local function ensureInitialized()
	if initialized then
		return
	end
	initialized = true
	for _, instance in CollectionService:GetTagged(Gravity.TAG) do
		addBody(instance)
	end
	CollectionService:GetInstanceAddedSignal(Gravity.TAG):Connect(addBody)
	CollectionService:GetInstanceRemovedSignal(Gravity.TAG):Connect(removeBody)
end

-- Pure maths: the acceleration one body gives to a point at `position`.
function Gravity.pull(
	center: Vector3,
	radius: number,
	surfaceGravity: number,
	influenceRadius: number,
	position: Vector3
): Vector3
	local offset = center - position
	local distance = offset.Magnitude
	if distance < 1e-3 or distance >= influenceRadius then
		return Vector3.zero
	end

	-- Inside the planet the pull stays at its surface value.
	local effectiveDistance = math.max(distance, radius)
	local strength = surfaceGravity * (radius / effectiveDistance) ^ 2

	local fadeStart = influenceRadius * (1 - FADE_FRACTION)
	if distance > fadeStart then
		strength *= (influenceRadius - distance) / (influenceRadius - fadeStart)
	end

	return offset / distance * strength
end

-- Total gravity acceleration (studs/s²) at a point in the world.
function Gravity.accelerationAt(position: Vector3): Vector3
	ensureInitialized()
	local total = Vector3.zero
	for _, part in bodies do
		local surfaceGravity = part:GetAttribute("SurfaceGravity")
		local influenceRadius = part:GetAttribute("InfluenceRadius")
		if typeof(surfaceGravity) == "number" and typeof(influenceRadius) == "number" then
			total += Gravity.pull(
				part.Position,
				part.Size.X / 2,
				surfaceGravity,
				influenceRadius,
				position
			)
		end
	end
	return total
end

return Gravity
