--!strict
-- Finding the ground on a round world.
--
--   local hit = Surface.groundAt(earthCenter, direction, 400, params)
--   if hit then model:PivotTo(Surface.standingCFrame(hit.Position, direction, spin)) end

local Workspace = game:GetService("Workspace")

local VectorMath = require(script.Parent:WaitForChild("VectorMath"))

local Surface = {}

-- Casts a ray from far above the surface straight down toward the body's
-- centre, and returns the first thing it hits (terrain or parts).
-- `fromRadius` must be above the highest mountain of that body.
function Surface.groundAt(
	center: Vector3,
	direction: Vector3,
	fromRadius: number,
	params: RaycastParams?
): RaycastResult?
	local up = direction.Unit
	local origin = center + up * fromRadius
	return Workspace:Raycast(origin, -up * fromRadius, params)
end

-- A CFrame standing at a point on a planet with "up" away from the centre,
-- turned by `spin` radians around that up.
function Surface.standingCFrame(position: Vector3, up: Vector3, spin: number?): CFrame
	local unitUp = up.Unit
	local look = VectorMath.anyPerpendicular(unitUp)
	if spin then
		look = CFrame.fromAxisAngle(unitUp, spin):VectorToWorldSpace(look)
	end
	return VectorMath.lookAlong(position, look, unitUp)
end

-- Unit direction from latitude/longitude in degrees, for a body whose axis
-- runs along world X (north pole at +X), with longitude 0 at world +Y.
-- The Earth's village sits at latitude 0, longitude 0.
function Surface.directionFromLatLon(latitude: number, longitude: number): Vector3
	local lat = math.rad(latitude)
	local lon = math.rad(longitude)
	local ring = math.cos(lat)
	return Vector3.new(math.sin(lat), ring * math.cos(lon), ring * math.sin(lon))
end

-- Latitude/longitude in degrees of a unit direction (inverse of the above).
function Surface.latLonFromDirection(direction: Vector3): (number, number)
	local unit = direction.Unit
	local latitude = math.deg(math.asin(math.clamp(unit.X, -1, 1)))
	local longitude = math.deg(math.atan2(unit.Z, unit.Y))
	return latitude, longitude
end

return Surface
