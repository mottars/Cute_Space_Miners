--!strict
--!native
-- Small maths for the round Earth: smooth steps, layered noise and
-- great-circle arcs. Directions are unit vectors from the Earth's centre;
-- angles are in radians unless a name says otherwise.

local Geo = {}

Geo.DEG = math.pi / 180

function Geo.clamp(x: number, low: number, high: number): number
	if x < low then
		return low
	elseif x > high then
		return high
	end
	return x
end

function Geo.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Hermite smooth step: 0 at edge0, 1 at edge1 (edges may be reversed).
function Geo.smooth(edge0: number, edge1: number, x: number): number
	local t = (x - edge0) / (edge1 - edge0)
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return t * t * (3 - 2 * t)
end

-- Angle between two unit vectors.
function Geo.angle(a: Vector3, b: Vector3): number
	local d = a:Dot(b)
	if d >= 1 then
		return 0
	elseif d <= -1 then
		return math.pi
	end
	return math.acos(d)
end

-- Fractal noise in about [-1, 1]: `octaves` layers of math.noise, each
-- twice the frequency and half the strength of the one before. `seed`
-- shifts the pattern so different uses do not look alike.
function Geo.fbm(p: Vector3, frequency: number, octaves: number, seed: number): number
	local total = 0
	local amplitude = 1
	local norm = 0
	local f = frequency
	local x, y, z = p.X, p.Y, p.Z
	for octave = 0, octaves - 1 do
		total += amplitude * math.noise(
			x * f + seed * 17.31 + octave * 31.7,
			y * f + seed * 5.13 + octave * 11.3,
			z * f + seed * 9.77 + octave * 23.9
		)
		norm += amplitude
		amplitude *= 0.5
		f *= 2
	end
	return total / norm
end

-- Bends a direction a little with low-frequency noise, so shapes built from
-- circles and arcs (continents, mountain chains) look organic.
function Geo.warp(p: Vector3, amount: number, seed: number): Vector3
	local q = Vector3.new(
		p.X + amount * Geo.fbm(p, 1.7, 3, seed),
		p.Y + amount * Geo.fbm(p, 1.7, 3, seed + 1),
		p.Z + amount * Geo.fbm(p, 1.7, 3, seed + 2)
	)
	return q.Unit
end

-- A piece of great circle between two unit vectors (or a single point when
-- both are the same).
export type Arc = {
	a: Vector3,
	b: Vector3,
	normal: Vector3?, -- unit normal of the great circle's plane
	length: number, -- radians
	mid: Vector3, -- unit vector halfway along
	half: number, -- radians from the middle to either end
}

function Geo.arc(a: Vector3, b: Vector3): Arc
	local length = Geo.angle(a, b)
	local normal: Vector3? = nil
	if length > 1e-6 then
		normal = a:Cross(b).Unit
	end
	local sum = a + b
	local mid = if sum.Magnitude > 1e-6 then sum.Unit else a
	return {
		a = a,
		b = b,
		normal = normal,
		length = length,
		mid = mid,
		half = length / 2,
	}
end

-- Angular distance from p to the arc, and how far along the arc (0..1) the
-- closest point is.
function Geo.arcDistance(arc: Arc, p: Vector3): (number, number)
	local normal = arc.normal
	if not normal then
		return Geo.angle(p, arc.a), 0
	end
	local pn = p:Dot(normal)
	local q = p - normal * pn
	local qm = q.Magnitude
	if qm > 1e-9 then
		q /= qm
		if arc.a:Cross(q):Dot(normal) >= 0 and q:Cross(arc.b):Dot(normal) >= 0 then
			return math.asin(math.min(math.abs(pn), 1)), Geo.angle(arc.a, q) / arc.length
		end
	end
	local da = Geo.angle(p, arc.a)
	local db = Geo.angle(p, arc.b)
	if da < db then
		return da, 0
	end
	return db, 1
end

-- Quick rejection: true when p is certainly farther than `reach` radians
-- from the arc.
function Geo.arcFar(arc: Arc, p: Vector3, reach: number): boolean
	return p:Dot(arc.mid) < math.cos(math.min(arc.half + reach, math.pi))
end

-- Point along an arc (t from 0 to 1).
function Geo.arcPoint(arc: Arc, t: number): Vector3
	local normal = arc.normal
	if not normal then
		return arc.a
	end
	return CFrame.fromAxisAngle(normal, arc.length * t):VectorToWorldSpace(arc.a)
end

-- Uniformly random unit vector.
function Geo.randomDirection(rng: Random): Vector3
	local z = rng:NextNumber(-1, 1)
	local theta = rng:NextNumber(0, 2 * math.pi)
	local ring = math.sqrt(1 - z * z)
	return Vector3.new(ring * math.cos(theta), z, ring * math.sin(theta))
end

-- Random unit vector within `radius` radians of `center` (uniform on the
-- spherical cap).
function Geo.randomInCap(rng: Random, center: Vector3, radius: number): Vector3
	local cosMax = math.cos(radius)
	local z = rng:NextNumber(cosMax, 1)
	local theta = rng:NextNumber(0, 2 * math.pi)
	local ring = math.sqrt(math.max(1 - z * z, 0))
	local side = if math.abs(center.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	local u = center:Cross(side).Unit
	local v = center:Cross(u)
	return (center * z + (u * math.cos(theta) + v * math.sin(theta)) * ring).Unit
end

return Geo
