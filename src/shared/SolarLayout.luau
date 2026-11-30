--!strict
-- Where every celestial body sits in the world.
--
-- The Earth is at the world origin (where floating-point precision is best,
-- and where every player starts). The Sun sits along the lighting's sun
-- direction, so shadows point away from the Sun you see in the sky. All the
-- other bodies lie in one plane through the Sun, the ecliptic, at the
-- distance and angle given in Data/bodies.json:
--   * a planet orbiting the Sun at angle 0 sits where the Earth is; positive
--     angles go around the Sun;
--   * a moon at angle 0 sits on the far side of its planet from the Sun.
-- Nothing orbits yet: the solar system is a still picture for now.

local GameData = require(script.Parent:WaitForChild("GameData"))

local SolarLayout = {}

export type Frame = {
	towardSun: Vector3, -- unit vector from the Earth toward the Sun
	normal: Vector3, -- unit normal of the ecliptic plane
}

-- The ecliptic plane for a given sun direction. Its normal is kept as close
-- as possible to world X, which is the Earth's axis (poles at ±X), so the
-- planets line up along a band across the sky seen from the equator.
function SolarLayout.frame(sunDirection: Vector3): Frame
	local towardSun = if sunDirection.Magnitude > 1e-6 then sunDirection.Unit else Vector3.yAxis
	local normal = Vector3.xAxis - towardSun * towardSun:Dot(Vector3.xAxis)
	if normal.Magnitude < 0.1 then
		normal = Vector3.zAxis - towardSun * towardSun:Dot(Vector3.zAxis)
	end
	return {
		towardSun = towardSun,
		normal = normal.Unit,
	}
end

local function rotate(frame: Frame, direction: Vector3, degrees: number): Vector3
	return CFrame.fromAxisAngle(frame.normal, math.rad(degrees)):VectorToWorldSpace(direction)
end

-- World position of every body, keyed by body id.
function SolarLayout.compute(sunDirection: Vector3): { [string]: Vector3 }
	local frame = SolarLayout.frame(sunDirection)
	local earth = GameData.bodies.earth
	local sunPosition = frame.towardSun * (if earth then earth.orbitDistance else 9000)

	local positions: { [string]: Vector3 } = {}
	local resolving: { [string]: boolean } = {}

	local function resolve(id: string): Vector3
		local known = positions[id]
		if known then
			return known
		end
		local body = GameData.bodies[id]
		if not body or not body.parent or resolving[id] then
			-- The Sun (and anything broken) sits at the Sun's position.
			positions[id] = sunPosition
			return sunPosition
		end
		resolving[id] = true

		local position: Vector3
		if body.parent == "sun" then
			local fromSun = rotate(frame, -frame.towardSun, body.orbitAngle)
			position = sunPosition + fromSun * body.orbitDistance
		else
			local parentPosition = resolve(body.parent)
			local away = parentPosition - sunPosition
			away = if away.Magnitude > 1e-3 then away.Unit else -frame.towardSun
			position = parentPosition + rotate(frame, away, body.orbitAngle) * body.orbitDistance
		end

		resolving[id] = nil
		positions[id] = position
		return position
	end

	for _, body in GameData.bodyList do
		resolve(body.id)
	end
	-- The Earth is exactly at the origin, whatever rounding says.
	positions.earth = Vector3.zero
	return positions
end

return SolarLayout
