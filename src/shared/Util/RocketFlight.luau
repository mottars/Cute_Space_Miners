--!strict
-- The path of a rocket trip, the same on the server and on every client.
--
-- A trip has three parts:
--   1. climb   straight up along the ground's normal, speeding up;
--   2. cruise  a smooth curve to a point above the landing spot that goes
--              around every planet, moon and the Sun (the `obstacles`). Near
--              the end the rocket flips over;
--   3. drop    straight down the landing spot's normal, tail first, slowing
--              to a gentle touchdown.
--
-- The server builds the plan and puts it, encoded, on the rocket (attribute
-- "FlightPlan", with "FlightStart" = server time of take-off). Clients move
-- the rocket themselves every frame with `sample`, so the trip looks smooth
-- even at thousands of studs per second.
--
-- Pivots are the rocket's base on the ground: UpVector is the nose.

local HttpService = game:GetService("HttpService")

local VectorMath = require(script.Parent:WaitForChild("VectorMath"))

local RocketFlight = {}

RocketFlight.PLAN_ATTRIBUTE = "FlightPlan"
RocketFlight.START_ATTRIBUTE = "FlightStart"

local POINTS = 96 -- cruise path resolution
local AVOID_PASSES = 24
local CLIMB_TIME = 3.5 -- seconds
local DROP_TIME = 4.5
local FLIP_TIME = 2.5 -- the last seconds of the cruise
local MIN_CRUISE = 4
local MAX_CRUISE = 16
local CRUISE_SPEED = 2400 -- studs/s that add one second of cruise
local ENDPOINT_CLEARANCE = 15 -- studs kept between an endpoint and a shrunk obstacle

export type Obstacle = { center: Vector3, radius: number }

export type Options = {
	start: CFrame, -- rocket base at take-off (UpVector = up there)
	ground: Vector3, -- landing point
	up: Vector3, -- up at the landing point
	climb: number, -- studs of the straight climb
	drop: number, -- studs of the straight drop
	obstacles: { Obstacle },
}

export type Plan = {
	start: CFrame,
	ground: Vector3,
	up: Vector3,
	climb: number,
	drop: number,
	points: { Vector3 },
	climbTime: number,
	cruiseTime: number,
	dropTime: number,
	total: number,
	-- Worked out from the above (not encoded):
	lengths: { number }, -- distance along the path at each point
	length: number,
	frames: { CFrame }, -- rotation at each point (UpVector along the path)
	flipped: CFrame, -- rotation during the drop
	climbSpeed: number,
	dropSpeed: number,
}

local function bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: number): Vector3
	local u = 1 - t
	return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t)
end

type Sphere = { center: Vector3, radius: number, side: Vector3 }

-- Moves a point that is inside a sphere out to its surface, sideways from
-- the straight line of the trip (so the path goes around, not back).
local function pushOut(point: Vector3, sphere: Sphere, chord: Vector3): Vector3
	local offset = point - sphere.center
	local r = sphere.radius
	if offset.Magnitude >= r then
		return point
	end
	local along = math.clamp(offset:Dot(chord), -r * 0.98, r * 0.98)
	local lateral = offset - chord * offset:Dot(chord)
	if lateral.Magnitude < 1 then
		lateral = sphere.side
	end
	local out = math.sqrt(r * r - along * along)
	return sphere.center + chord * along + lateral.Unit * out
end

-- Rotation of each path point, carried along the path without twisting.
local function makeFrames(
	points: { Vector3 },
	first: CFrame,
	startDir: Vector3,
	endDir: Vector3
): { CFrame }
	local count = #points
	local frames: { CFrame } = {}
	local previousDir = startDir
	local frame = VectorMath.rotationBetween(first.UpVector, startDir) * first.Rotation
	for index = 1, count do
		local dir: Vector3
		if index == 1 then
			dir = startDir
		elseif index == count then
			dir = endDir
		else
			local span = points[index + 1] - points[index - 1]
			dir = if span.Magnitude > 1e-4 then span.Unit else previousDir
		end
		frame = VectorMath.rotationBetween(previousDir, dir) * frame
		frames[index] = frame
		previousDir = dir
	end
	return frames
end

-- Fills the worked-out fields of a plan.
local function finish(plan: Plan): Plan
	local points = plan.points
	local lengths: { number } = { 0 }
	for index = 2, #points do
		lengths[index] = lengths[index - 1] + (points[index] - points[index - 1]).Magnitude
	end
	plan.lengths = lengths
	plan.length = math.max(lengths[#lengths], 1)
	local up0 = plan.start.UpVector
	local up1 = plan.up.Unit
	plan.frames = makeFrames(points, plan.start, up0, -up1)
	local last = plan.frames[#plan.frames]
	-- Half a turn around the rocket's side: the nose now points away from
	-- the ground, so it comes down tail first.
	local flipped = last * CFrame.Angles(math.pi, 0, 0)
	plan.flipped = VectorMath.rotationBetween(flipped.UpVector, up1) * flipped
	plan.climbSpeed = 2 * plan.climb / plan.climbTime
	plan.dropSpeed = 2 * plan.drop / plan.dropTime
	plan.total = plan.climbTime + plan.cruiseTime + plan.dropTime
	return plan
end

function RocketFlight.build(options: Options): Plan
	local start = options.start
	local up0 = start.UpVector
	local up1 = options.up.Unit
	local from = start.Position + up0 * options.climb
	local to = options.ground + up1 * options.drop
	local distance = (to - from).Magnitude
	local chord = if distance > 1 then (to - from) / distance else up0
	local handle = math.clamp(distance * 0.35, 80, 5000)
	local c1 = from + up0 * handle
	local c2 = to + up1 * handle

	-- Spheres to keep out of. One that holds an end of the cruise (the
	-- viewpoint above a giant, inside its rings) shrinks to leave it out.
	local spheres: { Sphere } = {}
	for _, obstacle in options.obstacles do
		local radius = obstacle.radius
		for _, endpoint in { from, to } do
			radius = math.min(radius, (endpoint - obstacle.center).Magnitude - ENDPOINT_CLEARANCE)
		end
		if radius > 1 then
			local closest = from + chord * (obstacle.center - from):Dot(chord)
			local side = closest - obstacle.center
			if side.Magnitude < 1 then
				side = VectorMath.anyPerpendicular(chord)
			end
			table.insert(spheres, { center = obstacle.center, radius = radius, side = side.Unit })
		end
	end

	local points: { Vector3 } = {}
	for index = 0, POINTS do
		points[index + 1] = bezier(from, c1, c2, to, index / POINTS)
	end
	local count = #points
	local function pushAll()
		-- The first and last two points stay, to keep the start and end
		-- straight along the normals.
		for index = 3, count - 2 do
			local point = points[index]
			for _, sphere in spheres do
				point = pushOut(point, sphere, chord)
			end
			points[index] = point
		end
	end
	if #spheres > 0 then
		for _ = 1, AVOID_PASSES do
			pushAll()
			local smoothed = table.clone(points)
			for index = 3, count - 2 do
				smoothed[index] = (points[index - 1] + points[index] * 2 + points[index + 1]) / 4
			end
			points = smoothed
		end
		pushAll()
	end

	local length = 0
	for index = 2, count do
		length += (points[index] - points[index - 1]).Magnitude
	end
	local climbSpeed = 2 * options.climb / CLIMB_TIME
	local dropSpeed = 2 * options.drop / DROP_TIME
	-- Long enough for the speed curve never to run backwards.
	local cruise = math.clamp(3 + length / CRUISE_SPEED, MIN_CRUISE, MAX_CRUISE)
	cruise = math.min(cruise, 2.9 * length / math.max(climbSpeed, dropSpeed, 1))
	cruise = math.max(cruise, 1.5)

	return finish({
		start = start,
		ground = options.ground,
		up = up1,
		climb = options.climb,
		drop = options.drop,
		points = points,
		climbTime = CLIMB_TIME,
		cruiseTime = cruise,
		dropTime = DROP_TIME,
		total = 0,
		lengths = {},
		length = 0,
		frames = {},
		flipped = CFrame.identity,
		climbSpeed = 0,
		dropSpeed = 0,
	})
end

-- Position and rotation on the cruise at `distance` along it.
local function alongPath(plan: Plan, distance: number): (Vector3, CFrame)
	local lengths = plan.lengths
	local points = plan.points
	local low, high = 1, #lengths
	while high - low > 1 do
		local middle = (low + high) // 2
		if lengths[middle] <= distance then
			low = middle
		else
			high = middle
		end
	end
	local span = lengths[high] - lengths[low]
	local alpha = if span > 1e-6 then math.clamp((distance - lengths[low]) / span, 0, 1) else 0
	return points[low]:Lerp(points[high], alpha), plan.frames[low]:Lerp(plan.frames[high], alpha)
end

local function smoothstep(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- The rocket's pivot `time` seconds after take-off.
function RocketFlight.sample(plan: Plan, time: number): CFrame
	local start = plan.start
	if time <= 0 then
		return start
	end
	if time < plan.climbTime then
		local u = time / plan.climbTime
		return start.Rotation + start.Position + start.UpVector * (plan.climb * u * u)
	end
	time -= plan.climbTime
	if time < plan.cruiseTime then
		local tc = plan.cruiseTime
		local u = time / tc
		local u2, u3 = u * u, u * u * u
		-- Cubic Hermite: leaves at the climb's speed, arrives at the drop's.
		local distance = (u3 - 2 * u2 + u) * tc * plan.climbSpeed
			+ (-2 * u3 + 3 * u2) * plan.length
			+ (u3 - u2) * tc * plan.dropSpeed
		local position, rotation = alongPath(plan, math.clamp(distance, 0, plan.length))
		local flipTime = math.min(FLIP_TIME, tc * 0.45)
		local flip = smoothstep((time - (tc - flipTime)) / flipTime)
		if flip > 0 then
			rotation *= CFrame.Angles(math.pi * flip, 0, 0)
		end
		return rotation + position
	end
	time -= plan.cruiseTime
	local u = math.clamp(time / plan.dropTime, 0, 1)
	local fallen = plan.drop * (1 - (1 - u) * (1 - u))
	local top = plan.ground + plan.up * plan.drop
	return plan.flipped + (top - plan.up * fallen)
end

-- Encoding for the rocket's attribute ---------------------------------------

local function packVector(list: { number }, vector: Vector3)
	table.insert(list, math.round(vector.X * 100) / 100)
	table.insert(list, math.round(vector.Y * 100) / 100)
	table.insert(list, math.round(vector.Z * 100) / 100)
end

function RocketFlight.encode(plan: Plan): string
	local points: { number } = {}
	for _, point in plan.points do
		packVector(points, point)
	end
	return HttpService:JSONEncode({
		start = { plan.start:GetComponents() },
		ground = { plan.ground.X, plan.ground.Y, plan.ground.Z },
		up = { plan.up.X, plan.up.Y, plan.up.Z },
		climb = plan.climb,
		drop = plan.drop,
		points = points,
		times = { plan.climbTime, plan.cruiseTime, plan.dropTime },
	})
end

function RocketFlight.decode(text: string): Plan?
	local ok, data = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	if not ok or typeof(data) ~= "table" then
		return nil
	end
	local decoded = data :: any
	local ok2, plan = pcall(function(): Plan
		local flat = decoded.points
		local points: { Vector3 } = {}
		for index = 1, #flat - 2, 3 do
			table.insert(points, Vector3.new(flat[index], flat[index + 1], flat[index + 2]))
		end
		assert(#points >= 2, "too few points")
		return finish({
			start = CFrame.new(table.unpack(decoded.start)),
			ground = Vector3.new(decoded.ground[1], decoded.ground[2], decoded.ground[3]),
			up = Vector3.new(decoded.up[1], decoded.up[2], decoded.up[3]).Unit,
			climb = decoded.climb,
			drop = decoded.drop,
			points = points,
			climbTime = decoded.times[1],
			cruiseTime = decoded.times[2],
			dropTime = decoded.times[3],
			total = 0,
			lengths = {},
			length = 0,
			frames = {},
			flipped = CFrame.identity,
			climbSpeed = 0,
			dropSpeed = 0,
		})
	end)
	return if ok2 then plan else nil
end

return RocketFlight
