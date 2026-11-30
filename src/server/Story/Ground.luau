--!strict
-- The ground and "up" on the Earth, where the whole story happens. The Earth
-- is round: "up" at a point is away from its centre.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local VectorMath = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("VectorMath")
)

local World = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("World"))

local DEFAULT_RADIUS = 240

local Ground = {}

-- Ray filters: terrain and the Earth's Ground folder (where you walk).
-- "solid" passes through water, "surface" stops on it.
local solidParams: RaycastParams? = nil
local surfaceParams: RaycastParams? = nil

local function makeParams(ignoreWater: boolean): RaycastParams?
	local context = World.getContext("earth")
	if not context then
		return nil
	end
	local list: { Instance } = { Workspace.Terrain }
	local groundFolder = context.model:FindFirstChild("Ground")
	if groundFolder then
		table.insert(list, groundFolder)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = list
	params.IgnoreWater = ignoreWater
	return params
end

local function getParams(hitWater: boolean): RaycastParams?
	if hitWater then
		if not surfaceParams then
			surfaceParams = makeParams(false)
		end
		return surfaceParams
	end
	if not solidParams then
		solidParams = makeParams(true)
	end
	return solidParams
end

function Ground.center(): Vector3
	local context = World.getContext("earth")
	return if context then context.center else Vector3.zero
end

function Ground.radius(): number
	local context = World.getContext("earth")
	return if context then context.radius else DEFAULT_RADIUS
end

-- Away from the Earth's centre.
function Ground.up(position: Vector3): Vector3
	local offset = position - Ground.center()
	return if offset.Magnitude > 1e-3 then offset.Unit else Vector3.yAxis
end

-- The ground straight below a point (toward the Earth's centre), searching
-- from `above` studs over the point down to `depth` studs under it.
function Ground.below(
	position: Vector3,
	above: number?,
	depth: number?,
	hitWater: boolean?
): Vector3?
	local params = getParams(hitWater == true)
	if not params then
		return nil
	end
	local up = Ground.up(position)
	local fromAbove = above or 20
	local hit =
		Workspace:Raycast(position + up * fromAbove, -up * (fromAbove + (depth or 60)), params)
	return if hit then hit.Position else nil
end

-- The ground in a direction from the Earth's centre (sea level if the ray
-- finds nothing).
function Ground.at(direction: Vector3): Vector3
	local unit = if direction.Magnitude > 1e-6 then direction.Unit else Vector3.yAxis
	return World.groundAt("earth", unit) or (Ground.center() + unit * Ground.radius())
end

-- The ground near `origin`, moved along the surface by a sideways offset.
function Ground.offset(origin: Vector3, offset: Vector3): Vector3
	return Ground.at(origin + offset - Ground.center())
end

-- Two unit vectors along the ground for this "up".
function Ground.tangents(up: Vector3): (Vector3, Vector3)
	local first = VectorMath.anyPerpendicular(up)
	return first, up:Cross(first)
end

-- A point on a ring around `center`, along the ground.
function Ground.ring(center: Vector3, radius: number, angle: number): Vector3
	local first, second = Ground.tangents(Ground.up(center))
	return Ground.offset(center, (first * math.cos(angle) + second * math.sin(angle)) * radius)
end

return Ground
