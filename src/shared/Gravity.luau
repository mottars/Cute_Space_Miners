--!strict
-- Planet gravity, in the spirit of Mario Galaxy and Outer Wilds.
--
-- Workspace.Gravity is set to 0, and every celestial body tagged
-- "GravityBody" pulls things toward its own centre instead.
--
-- Outside a body (r >= R) the pull follows the inverse-square law:
--     g(r) = g_s * (R / r)^2
-- Inside, only the mass below you counts. Bodies have two layers, a core of
-- radius k*R that is q times denser than the mantle:
--     g(r) = g_s * (R^2 / r^2) * M(r) / M(R)
--     M(r) ~ q r^3                       (r <= kR)
--     M(r) ~ q (kR)^3 + r^3 - (kR)^3     (kR < r <= R)
-- With q = 1 (uniform density) gravity falls in a straight line to zero at
-- the centre. With a dense core it first grows as you dig down, peaks at the
-- core boundary and then falls to zero.
--
-- Spheres of influence: the world is static for now (no orbits yet), so a
-- moon must not be pulled off its own surface by its planet. Each body only
-- acts inside its InfluenceRadius, and smaller spheres win over the larger
-- ones that contain them (the parent's pull is blended back in near the edge
-- of the smaller sphere). This is the "patched conics" idea used by space
-- games and real mission planners.
--
-- A body is a BasePart at the body's centre with attributes:
--   BodyId              string   e.g. "earth" (see Data/bodies.json)
--   Radius              number?  studs; default Size.X / 2 (parts larger than
--                                2048 studs need it, see World)
--   SurfaceGravity      number   studs/s² at the surface
--   InfluenceRadius     number   studs from the centre where the pull ends
--   CoreRadiusFraction  number?  k, default 0.5
--   CoreDensityRatio    number?  q, default 1 (uniform)

local CollectionService = game:GetService("CollectionService")

local Gravity = {}

Gravity.TAG = "GravityBody"

-- The outer 20% of a sphere of influence fades the pull out.
local FADE_FRACTION = 0.2

type BodyInfo = {
	part: BasePart,
	influence: number,
	connection: RBXScriptConnection,
}

local bodies: { BodyInfo } = {}
local initialized = false

local function readNumber(part: BasePart, name: string, default: number): number
	local value = part:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function sortBodies()
	-- Smallest sphere of influence first: inner spheres win.
	table.sort(bodies, function(a, b)
		return a.influence < b.influence
	end)
end

local function addBody(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	for _, info in bodies do
		if info.part == instance then
			return
		end
	end
	local part: BasePart = instance
	local info: BodyInfo
	info = {
		part = part,
		influence = readNumber(part, "InfluenceRadius", 0),
		-- The influence radius decides the order, so keep it up to date.
		connection = part:GetAttributeChangedSignal("InfluenceRadius"):Connect(function()
			info.influence = readNumber(part, "InfluenceRadius", 0)
			sortBodies()
		end),
	}
	table.insert(bodies, info)
	sortBodies()
end

local function removeBody(instance: Instance)
	for index, info in bodies do
		if info.part == instance then
			info.connection:Disconnect()
			table.remove(bodies, index)
			return
		end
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

-- Pure maths: strength of the pull (studs/s², always >= 0) at distance r
-- from the centre of a body. Exposed for tests and for the HUD.
function Gravity.strengthAt(
	radius: number,
	surfaceGravity: number,
	coreFraction: number,
	coreDensityRatio: number,
	r: number
): number
	if r >= radius then
		return surfaceGravity * (radius / r) ^ 2
	end
	if r <= 1e-6 then
		return 0
	end
	local k = math.clamp(coreFraction, 0, 1)
	local q = math.max(coreDensityRatio, 0)
	local coreRadius = k * radius
	local coreMass = q * coreRadius ^ 3
	local totalMass = coreMass + radius ^ 3 - coreRadius ^ 3
	local massBelow = if r <= coreRadius then q * r ^ 3 else coreMass + r ^ 3 - coreRadius ^ 3
	return surfaceGravity * (radius * radius) / (r * r) * massBelow / totalMass
end

-- How much of a body's pull applies at distance r: 1 inside, fading to 0 at
-- the edge of its sphere of influence.
local function influenceWeight(influence: number, r: number): number
	if r >= influence then
		return 0
	end
	local fadeStart = influence * (1 - FADE_FRACTION)
	if r <= fadeStart then
		return 1
	end
	return (influence - r) / (influence - fadeStart)
end

-- Radius of a gravity body in studs.
function Gravity.radiusOf(part: BasePart): number
	return readNumber(part, "Radius", part.Size.X / 2)
end

local function pullFrom(part: BasePart, position: Vector3): (Vector3, number)
	local offset = part.Position - position
	local r = offset.Magnitude
	if r < 1e-3 then
		return Vector3.zero, 0
	end
	local strength = Gravity.strengthAt(
		Gravity.radiusOf(part),
		readNumber(part, "SurfaceGravity", 0),
		readNumber(part, "CoreRadiusFraction", 0.5),
		readNumber(part, "CoreDensityRatio", 1),
		r
	)
	return offset / r * strength, r
end

-- Total gravity acceleration (studs/s²) at a point in the world.
function Gravity.accelerationAt(position: Vector3): Vector3
	ensureInitialized()
	local total = Vector3.zero
	local remaining = 1
	for _, info in bodies do
		local part = info.part
		local r = (part.Position - position).Magnitude
		local weight = influenceWeight(info.influence, r)
		if weight > 0 then
			local pull = pullFrom(part, position)
			total += pull * (weight * remaining)
			remaining *= 1 - weight
			if remaining < 1e-3 then
				break
			end
		end
	end
	return total
end

-- The body whose sphere of influence you are in (the innermost one), if any.
function Gravity.dominantBody(position: Vector3): BasePart?
	ensureInitialized()
	for _, info in bodies do
		if (info.part.Position - position).Magnitude < info.influence then
			return info.part
		end
	end
	return nil
end

-- "Up" at a point: away from gravity. Falls back when there is no gravity.
function Gravity.upAt(position: Vector3, fallback: Vector3): Vector3
	local gravity = Gravity.accelerationAt(position)
	if gravity.Magnitude > 1e-3 then
		return -gravity.Unit
	end
	return fallback
end

-- All registered gravity bodies (do not modify the returned list).
function Gravity.getBodies(): { BasePart }
	ensureInitialized()
	local list = table.create(#bodies)
	for _, info in bodies do
		table.insert(list, info.part)
	end
	return list
end

-- Finds the body with a given BodyId attribute.
function Gravity.findBody(bodyId: string): BasePart?
	ensureInitialized()
	for _, info in bodies do
		if info.part:GetAttribute("BodyId") == bodyId then
			return info.part
		end
	end
	return nil
end

return Gravity
