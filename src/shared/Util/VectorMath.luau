--!strict
-- Small vector helpers used by the planet gravity, the character controller
-- and the camera. Everything here is pure maths, so it is safe to use on the
-- client and the server.

local VectorMath = {}

local EPSILON = 1e-5

-- Removes the part of `vector` that points along `normal` (normal must be unit).
function VectorMath.projectOnPlane(vector: Vector3, normal: Vector3): Vector3
	return vector - normal * vector:Dot(normal)
end

-- Any unit vector perpendicular to `normal` (normal must be unit).
function VectorMath.anyPerpendicular(normal: Vector3): Vector3
	local reference = if math.abs(normal.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	return normal:Cross(reference).Unit
end

-- The shortest rotation that turns unit vector `from` into unit vector `to`.
function VectorMath.rotationBetween(from: Vector3, to: Vector3): CFrame
	local dot = math.clamp(from:Dot(to), -1, 1)
	if dot > 1 - EPSILON then
		return CFrame.identity
	end
	if dot < -1 + EPSILON then
		return CFrame.fromAxisAngle(VectorMath.anyPerpendicular(from), math.pi)
	end
	return CFrame.fromAxisAngle(from:Cross(to).Unit, math.acos(dot))
end

-- A tangent direction on the plane defined by `normal`, falling back to any
-- perpendicular direction when `vector` is (almost) parallel to the normal.
function VectorMath.tangent(vector: Vector3, normal: Vector3): Vector3
	local flat = VectorMath.projectOnPlane(vector, normal)
	if flat.Magnitude < EPSILON then
		return VectorMath.anyPerpendicular(normal)
	end
	return flat.Unit
end

-- Orientation whose UpVector is `up` and LookVector is `look`.
-- `look` must already be perpendicular to `up`; both must be unit.
function VectorMath.lookAlong(position: Vector3, look: Vector3, up: Vector3): CFrame
	return CFrame.fromMatrix(position, look:Cross(up), up, -look)
end

-- Frame-rate independent smoothing factor for Lerp: 1 - e^(-speed * dt).
function VectorMath.smoothAlpha(speed: number, dt: number): number
	return 1 - math.exp(-speed * dt)
end

return VectorMath
