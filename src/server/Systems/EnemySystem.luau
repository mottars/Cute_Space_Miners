--!strict
-- Alien enemies: the drones that guard the Escavador Colossal, and any other
-- Model tagged Enemy (like the Colossal's power cores).
--
-- Every enemy has the attributes EnemyId, Health and MaxHealth; while
-- Shielded is true, damage is blocked. Drones also have State ("patrol",
-- "chase", "charge" or "stunned"), which clients use for the eye glow.
--
-- Drones are small server-owned flying robots. They patrol a ring around
-- the place they guard, chase a player who comes close, flash their eye
-- (telegraph) and zap. The AI runs at 10 Hz and only moves the targets of
-- each drone's AlignPosition / AlignOrientation; the hover height comes from
-- the ground below (a ray toward the Earth's centre).
--
-- API (server):
--   EnemySystem.damage(model, amount, attacker?) -> (result, position?)
--       result: "hit" | "killed" | "blocked" | "ignored". Use
--       CombatSystem.damage instead, which also shows the hit to everyone.
--   EnemySystem.findEnemy(instance) -> Model?   the Enemy model it belongs to
--   EnemySystem.positionOf(model) / EnemySystem.radiusOf(model)
--   EnemySystem.stun(model, seconds) / EnemySystem.knockback(model, direction, speed)
--   EnemySystem.spawnDrone(position, home?, guarded?) -> Model?
--   EnemySystem.guard(options) / EnemySystem.stopGuard() / EnemySystem.clearDrones(explode)
--   EnemySystem.dronesNear(points, radius) -> number
--   EnemySystem.effect(kind, position, target?)  broadcast an "Enemy.Fx" effect
--   EnemySystem.died: Signal<Model, string, { Player }>  (model, EnemyId, who damaged it)
--
-- Remote "Enemy.Fx" (UnreliableRemoteEvent, server -> all clients):
--   (kind: string, position: Vector3, target: Vector3?) with kind "zap",
--   "explode", "core" or "spawn". Effects only, nothing to validate.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local StoryLib = script.Parent.Parent:WaitForChild("Story")
local Drone = require(StoryLib:WaitForChild("Drone"))
local Folders = require(StoryLib:WaitForChild("Folders"))
local Ground = require(StoryLib:WaitForChild("Ground"))
local Props = require(StoryLib:WaitForChild("Props"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))

-- Tuning
local TICK = 0.1 -- AI runs at 10 Hz
local HOVER_HEIGHT = 5 -- studs above the ground
local HOVER_SEARCH = 100 -- how far below a drone the ground is looked for
local BOB = 0.6 -- gentle up and down
local PATROL_SPEED = 8
local CHASE_SPEED = 13
local AGGRO_RANGE = 40 -- a player this close gets chased
local LOSE_RANGE = 55 -- ...until further than this
local LEASH_RANGE = 75 -- drones never chase further than this from home
local STANDOFF = 3.5 -- keeps this far from the player, sideways
local ZAP_RANGE = 7
local GUARD_SHOT_RANGE = 30 -- guards shoot a laser from this far
local ZAP_DAMAGE = 8
local ZAP_INTERVAL = 1.5 -- seconds from one zap to the next
local GUARD_DAMAGE = 3 -- a guard's laser hurts less (there are five of them)
local GUARD_INTERVAL = 3 -- ...and fires less often
local TELEGRAPH_TIME = 0.6 -- the eye glows this long before a zap
local PATROL_MIN = 26 -- guards patrol a ring this far from home...
local PATROL_MAX = 44 -- ...to this far
local LOOSE_PATROL = 14 -- other drones wander this far from home
local PERIMETER = 60 -- guards defend this far around the robot
local AGGRO_DELAY = 3 -- seconds inside the perimeter before the guards come
local CLOSE_AGGRO = 12 -- ...or this close to a guard, at once
local TOUCH_AGGRO = 22 -- ...or this close to the robot's feet, at once
local GUARD_MAX = 5
local GUARD_RESPAWN = 25 -- seconds
local GUARD_BURST_GAP = 0.9 -- between drones of the first wave
local KNOCK_TIME = 0.35
local KNOCK_DISTANCE_PER_SPEED = 0.25
local DESPAWN_DISTANCE = 160 -- a drone this far from home is removed
local DROPS_MIN = 1
local DROPS_MAX = 2

local EnemySystem = {}

EnemySystem.died = Signal.new() :: Signal.Signal<Model, string, { Player }>
EnemySystem.damaged = Signal.new() :: Signal.Signal<Model, number, Player?>

type DroneState = {
	model: Model,
	body: BasePart,
	alignPosition: AlignPosition,
	alignOrientation: AlignOrientation,
	home: Vector3, -- ground point it guards
	guarded: boolean, -- part of the guard wave (counts toward GUARD_MAX)
	state: string,
	target: Player?,
	waypoint: Vector3?, -- ground point it patrols to
	waitUntil: number,
	nextZap: number,
	chargeUntil: number,
	stunnedUntil: number,
	knockUntil: number,
	knockTarget: Vector3?,
	facing: Vector3,
	phase: number,
	post: Vector3?, -- guards: the point in the air they hold (on the robot's head)
	center: Vector3?, -- guards: the middle of the perimeter they defend
}

export type GuardOptions = {
	center: Vector3, -- ground point to protect
	spawnPoint: (() -> Vector3)?, -- where new drones appear (default: the patrol ring)
	maxAlive: number?,
	respawn: number?,
	posts: (() -> { Vector3 })?, -- where guards wait (default: around the center)
	startDelay: number?, -- seconds before the first drone comes out
}

type Guard = {
	center: Vector3,
	spawnPoint: (() -> Vector3)?,
	maxAlive: number,
	respawn: number,
	nextSpawn: number,
	burst: number,
	posts: (() -> { Vector3 })?,
	nextPost: number,
}

local drones: { [Model]: DroneState } = {}
local attackers: { [Model]: { [Player]: boolean } } = {}
local guard: Guard? = nil
local fxRemote: UnreliableRemoteEvent? = nil

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------

function EnemySystem.effect(kind: string, position: Vector3, target: Vector3?)
	local remote = fxRemote
	if remote then
		remote:FireAllClients(kind, position, target)
	end
end

-- The Enemy model that an instance (a part that was hit, say) belongs to.
function EnemySystem.findEnemy(instance: Instance?): Model?
	local current = instance
	while current and current ~= Workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, Tags.Enemy) then
			return current
		end
		current = current.Parent
	end
	return nil
end

function EnemySystem.positionOf(model: Model): Vector3
	local primary = model.PrimaryPart
	return if primary then primary.Position else model:GetPivot().Position
end

function EnemySystem.radiusOf(model: Model): number
	local primary = model.PrimaryPart
	if not primary then
		return 1
	end
	local size = primary.Size
	return math.max(size.X, size.Y, size.Z) / 2
end

local function characterOf(player: Player?): (BasePart?, Humanoid?)
	if not player or not player.Parent then
		return nil, nil
	end
	local character = player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return root, humanoid
end

local function setState(drone: DroneState, state: string)
	if drone.state ~= state then
		drone.state = state
		drone.model:SetAttribute("State", state)
	end
end

-- Hover point over the ground below `point` (or keeps the drone's height
-- when there is no ground, over a hole for example).
local function hoverOver(
	point: Vector3,
	fallbackHeight: Vector3,
	now: number,
	phase: number
): Vector3
	-- Reaches far down: guards wait high up on the robot's head.
	local ground = Ground.below(point, 12, HOVER_SEARCH, true)
	if not ground then
		return fallbackHeight
	end
	return ground + Ground.up(ground) * (HOVER_HEIGHT + math.sin(now * 2 + phase) * BOB)
end

local function ringPoint(center: Vector3, minRadius: number, maxRadius: number): Vector3
	return Ground.ring(
		center,
		minRadius + math.random() * (maxRadius - minRadius),
		math.random() * math.pi * 2
	)
end

local function dropScrap(position: Vector3)
	local folder = Folders.child("Drops")
	local up = Ground.up(position)
	local first, second = Ground.tangents(up)
	for _ = 1, math.random(DROPS_MIN, DROPS_MAX) do
		local angle = math.random() * math.pi * 2
		local offset = (first * math.cos(angle) + second * math.sin(angle))
			* (1 + math.random() * 2.5)
		local ground = Ground.below(position + offset, 4, 40) or Ground.offset(position, offset)
		Props.scrap(ground, Ground.up(ground), folder)
	end
end

local function removeDrone(drone: DroneState, explode: boolean, drops: boolean)
	local model = drone.model
	if drones[model] ~= drone then
		return
	end
	drones[model] = nil
	attackers[model] = nil
	local position = drone.body.Position
	if explode then
		EnemySystem.effect("explode", position)
	end
	if drops then
		dropScrap(position)
	end
	model:Destroy()
	local current = guard
	if drone.guarded and current then
		current.nextSpawn = math.max(current.nextSpawn, os.clock() + current.respawn)
	end
end

local function kill(model: Model)
	CollectionService:RemoveTag(model, Tags.Enemy)
	local who: { Player } = {}
	local set = attackers[model]
	attackers[model] = nil
	if set then
		for player in set do
			if player.Parent then
				table.insert(who, player)
			end
		end
	end
	local enemyId = model:GetAttribute("EnemyId")
	EnemySystem.died:Fire(model, if typeof(enemyId) == "string" then enemyId else "", who)
	local drone = drones[model]
	if drone then
		removeDrone(drone, true, true)
	end
end

----------------------------------------------------------------------------
-- Damage, stun and knockback
----------------------------------------------------------------------------

function EnemySystem.damage(model: Model, amount: number, attacker: Player?): (string, Vector3?)
	if not model.Parent or not CollectionService:HasTag(model, Tags.Enemy) then
		return "ignored", nil
	end
	local health = model:GetAttribute("Health")
	if typeof(health) ~= "number" or health <= 0 or amount ~= amount or amount <= 0 then
		return "ignored", nil
	end
	local position = EnemySystem.positionOf(model)
	if model:GetAttribute("Shielded") == true then
		return "blocked", position
	end
	local remaining = math.max(health - amount, 0)
	model:SetAttribute("Health", remaining)
	if attacker then
		local set = attackers[model]
		if not set then
			set = {}
			attackers[model] = set
			-- Cores destroyed by a story reset never die through kill().
			model.Destroying:Once(function()
				attackers[model] = nil
			end)
		end
		set[attacker] = true
		local drone = drones[model]
		if drone and characterOf(attacker) then
			-- Hit me? Now I chase you.
			drone.target = attacker
		end
	end
	EnemySystem.damaged:Fire(model, amount, attacker)
	if remaining <= 0 then
		kill(model)
		return "killed", position
	end
	return "hit", position
end

function EnemySystem.stun(model: Model, seconds: number)
	local drone = drones[model]
	if not drone then
		return
	end
	local now = os.clock()
	drone.stunnedUntil = math.max(drone.stunnedUntil, now + seconds)
	drone.nextZap = math.max(drone.nextZap, drone.stunnedUntil + 0.4)
	setState(drone, "stunned")
end

function EnemySystem.knockback(model: Model, direction: Vector3, speed: number)
	local drone = drones[model]
	if not drone or direction.Magnitude < 1e-3 then
		return
	end
	local now = os.clock()
	local position = drone.body.Position
	local up = Ground.up(position)
	local flat = VectorMath.tangent(direction, up)
	local pushed = position + flat * (speed * KNOCK_DISTANCE_PER_SPEED)
	drone.knockTarget = hoverOver(pushed, pushed, now, drone.phase)
	drone.knockUntil = now + KNOCK_TIME
	if drone.state == "charge" then
		-- A good hit interrupts the zap.
		setState(drone, "chase")
		drone.nextZap = math.max(drone.nextZap, now + 0.5)
	end
end

----------------------------------------------------------------------------
-- Drones
----------------------------------------------------------------------------

function EnemySystem.spawnDrone(position: Vector3, home: Vector3?, guarded: boolean?): Model?
	local up = Ground.up(position)
	local facing = VectorMath.anyPerpendicular(up)
	local built = Drone.build(VectorMath.lookAlong(position, facing, up))
	local model = built.model
	model.Parent = Folders.child("Drones")
	local body = built.body
	if body:CanSetNetworkOwnership() then
		body:SetNetworkOwner(nil)
	end
	local homePoint = home or (Ground.below(position, 4, 40) or position)
	local drone: DroneState = {
		model = model,
		body = body,
		alignPosition = built.alignPosition,
		alignOrientation = built.alignOrientation,
		home = homePoint,
		guarded = guarded == true,
		state = "patrol",
		target = nil,
		waypoint = nil,
		waitUntil = 0,
		nextZap = 0,
		chargeUntil = 0,
		stunnedUntil = 0,
		knockUntil = 0,
		knockTarget = nil,
		facing = facing,
		phase = math.random() * math.pi * 2,
	}
	drones[model] = drone
	CollectionService:AddTag(model, Tags.Enemy)
	EnemySystem.effect("spawn", position)
	return model
end

-- The closest player a drone can see and is allowed to chase.
local function findTarget(drone: DroneState, position: Vector3): Player?
	local best: Player? = nil
	local bestDistance = AGGRO_RANGE
	for _, player in Players:GetPlayers() do
		local root = characterOf(player)
		if root then
			local distance = (root.Position - position).Magnitude
			if
				distance < bestDistance
				and (root.Position - drone.home).Magnitude <= LEASH_RANGE
			then
				best = player
				bestDistance = distance
			end
		end
	end
	return best
end

-- When each player entered a guarded perimeter (os.clock()).
local nearSince: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

-- A guard's target: the closest player who has stayed inside the
-- perimeter for AGGRO_DELAY seconds, or who is right next to the guard or
-- touching the robot.
local function findGuardTarget(position: Vector3, center: Vector3, now: number): Player?
	local best: Player? = nil
	local bestDistance = math.huge
	for _, player in Players:GetPlayers() do
		local root = characterOf(player)
		if not root or (root.Position - center).Magnitude > PERIMETER then
			nearSince[player] = nil
			continue
		end
		local since = nearSince[player]
		if not since then
			since = now
			nearSince[player] = now
		end
		local distance = (root.Position - position).Magnitude
		local touching = (root.Position - center).Magnitude <= TOUCH_AGGRO
		local ready = now - since >= AGGRO_DELAY or distance <= CLOSE_AGGRO or touching
		if ready and distance < bestDistance then
			best = player
			bestDistance = distance
		end
	end
	return best
end

-- Guards shoot a long laser; other drones zap up close.
local function zapRange(drone: DroneState): number
	return if drone.center then GUARD_SHOT_RANGE else ZAP_RANGE
end

local function zap(drone: DroneState, now: number)
	local interval = if drone.center then GUARD_INTERVAL else ZAP_INTERVAL
	drone.nextZap = now + interval - TELEGRAPH_TIME
	setState(drone, "chase")
	local from = drone.body.Position
	local root, humanoid = characterOf(drone.target)
	if root and humanoid and (root.Position - from).Magnitude <= zapRange(drone) + 1.5 then
		humanoid:TakeDamage(if drone.center then GUARD_DAMAGE else ZAP_DAMAGE)
		EnemySystem.effect("zap", from, root.Position)
	else
		-- Missed: the zap fizzles into the air.
		EnemySystem.effect("zap", from, from + drone.facing * 4)
	end
end

-- Flies toward a ground point, following the ground's shape.
local function steer(drone: DroneState, goal: Vector3, speed: number, now: number)
	local position = drone.body.Position
	local up = Ground.up(position)
	local flat = VectorMath.projectOnPlane(goal - position, up)
	local distance = flat.Magnitude
	local step = position
	if distance > 0.5 then
		step = position + flat.Unit * math.min(distance, speed * 0.6)
		drone.facing = flat.Unit
	end
	drone.alignPosition.MaxVelocity = speed
	drone.alignPosition.Position = hoverOver(step, drone.alignPosition.Position, now, drone.phase)
end

local function tickDrone(drone: DroneState, now: number)
	local body = drone.body
	if not body.Parent then
		removeDrone(drone, false, false)
		return
	end
	local position = body.Position
	if (position - drone.home).Magnitude > DESPAWN_DISTANCE then
		removeDrone(drone, false, false)
		return
	end
	local up = Ground.up(position)

	if now < drone.stunnedUntil then
		setState(drone, "stunned")
		drone.alignPosition.MaxVelocity = 4
		drone.alignPosition.Position = position
		return
	elseif drone.state == "stunned" then
		setState(drone, "patrol")
	end

	local knockTarget = drone.knockTarget
	if knockTarget and now < drone.knockUntil then
		drone.alignPosition.MaxVelocity = 40
		drone.alignPosition.Position = knockTarget
		return
	end
	drone.knockTarget = nil

	if drone.state == "charge" then
		if now >= drone.chargeUntil then
			zap(drone, now)
		end
		return
	end

	-- Keep the current target while it is close enough, else look around.
	local targetRoot = characterOf(drone.target)
	local center = drone.center
	if center then
		-- A guard: chases only inside its perimeter.
		if not targetRoot or (targetRoot.Position - center).Magnitude > PERIMETER then
			drone.target = findGuardTarget(position, center, now)
			targetRoot = characterOf(drone.target)
		end
	elseif
		not targetRoot
		or (targetRoot.Position - position).Magnitude > LOSE_RANGE
		or (targetRoot.Position - drone.home).Magnitude > LEASH_RANGE
	then
		drone.target = findTarget(drone, position)
		targetRoot = characterOf(drone.target)
	end

	if targetRoot then
		setState(drone, "chase")
		local offset = targetRoot.Position - position
		local flat = VectorMath.projectOnPlane(offset, up)
		local toward = if flat.Magnitude > 0.1 then flat.Unit else drone.facing
		steer(drone, targetRoot.Position - toward * STANDOFF, CHASE_SPEED, now)
		drone.facing = toward
		if offset.Magnitude <= zapRange(drone) and now >= drone.nextZap then
			setState(drone, "charge")
			drone.chargeUntil = now + TELEGRAPH_TIME
			drone.alignPosition.Position = position
		end
	elseif drone.post then
		-- A guard with nobody to chase waits at its post, bobbing.
		setState(drone, "patrol")
		local post = drone.post :: Vector3
		drone.alignPosition.MaxVelocity = CHASE_SPEED
		drone.alignPosition.Position = post + up * (math.sin(now * 2 + drone.phase) * BOB)
		local outward = VectorMath.projectOnPlane(post - (drone.center or post), up)
		if outward.Magnitude > 0.1 then
			drone.facing = outward.Unit
		end
	else
		setState(drone, "patrol")
		local waypoint = drone.waypoint
		if waypoint and VectorMath.projectOnPlane(waypoint - position, up).Magnitude < 3 then
			drone.waypoint = nil
			waypoint = nil
			drone.waitUntil = now + 1 + math.random() * 1.5
		end
		if not waypoint and now >= drone.waitUntil then
			waypoint = if drone.guarded
				then ringPoint(drone.home, PATROL_MIN, PATROL_MAX)
				else ringPoint(drone.home, 3, LOOSE_PATROL)
			drone.waypoint = waypoint
		end
		if waypoint then
			steer(drone, waypoint, PATROL_SPEED, now)
		else
			drone.alignPosition.Position =
				hoverOver(position, drone.alignPosition.Position, now, drone.phase)
		end
	end

	drone.alignOrientation.CFrame =
		VectorMath.lookAlong(Vector3.zero, VectorMath.tangent(drone.facing, up), up)
end

----------------------------------------------------------------------------
-- Guard waves (the drones around the Colossal)
----------------------------------------------------------------------------

-- Keeps up to `maxAlive` drones guarding a place; a new one comes every
-- `respawn` seconds while there are fewer.
function EnemySystem.guard(options: GuardOptions)
	local maxAlive = options.maxAlive or GUARD_MAX
	guard = {
		center = options.center,
		spawnPoint = options.spawnPoint,
		maxAlive = maxAlive,
		respawn = options.respawn or GUARD_RESPAWN,
		nextSpawn = os.clock() + (options.startDelay or 0),
		burst = maxAlive,
		posts = options.posts,
		nextPost = 0,
	}
end

function EnemySystem.stopGuard()
	guard = nil
end

-- Removes every drone (with a little explosion when `explode`, no scrap).
function EnemySystem.clearDrones(explode: boolean)
	local list = {}
	for _, drone in drones do
		table.insert(list, drone)
	end
	for _, drone in list do
		CollectionService:RemoveTag(drone.model, Tags.Enemy)
		removeDrone(drone, explode, false)
	end
end

-- How many drones are within `radius` of any of the points.
function EnemySystem.dronesNear(points: { Vector3 }, radius: number): number
	local count = 0
	for _, drone in drones do
		local position = drone.body.Position
		for _, point in points do
			if (position - point).Magnitude <= radius then
				count += 1
				break
			end
		end
	end
	return count
end

function EnemySystem.droneCount(): number
	local count = 0
	for _ in drones do
		count += 1
	end
	return count
end

local function tickGuard(now: number)
	local current = guard
	if not current or now < current.nextSpawn then
		return
	end
	local alive = 0
	for _, drone in drones do
		if drone.guarded then
			alive += 1
		end
	end
	if alive >= current.maxAlive then
		current.burst = 0
		return
	end
	local spawnPoint = current.spawnPoint
	local position = if spawnPoint
		then spawnPoint()
		else ringPoint(current.center, PATROL_MIN, PATROL_MAX)
			+ Ground.up(current.center) * HOVER_HEIGHT
	-- Each drone holds its own post (on the robot's head). It chases a
	-- player who stays inside the perimeter for a few seconds, or who comes
	-- right up to it, and flies back once the player leaves.
	local model = EnemySystem.spawnDrone(position, current.center, true)
	local drone = model and drones[model]
	local postsOf = current.posts
	if drone and postsOf then
		local list = postsOf()
		if #list > 0 then
			drone.post = list[current.nextPost % #list + 1]
			drone.center = current.center
		end
	end
	current.nextPost += 1
	if current.burst > 1 then
		current.burst -= 1
		current.nextSpawn = now + GUARD_BURST_GAP
	else
		current.burst = 0
		current.nextSpawn = now + current.respawn
	end
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function EnemySystem.init()
	fxRemote = Net.unreliable("Enemy.Fx")

	DevSystem.register(
		"drone",
		"cria um drone perto de você",
		function(player: Player, _args: { string }): string?
			local root = characterOf(player)
			if not root then
				return "Você precisa estar no jogo."
			end
			local up = Ground.up(root.Position)
			local forward = VectorMath.tangent(root.CFrame.LookVector, up)
			local ground = Ground.offset(root.Position, forward * 10)
			EnemySystem.spawnDrone(ground + Ground.up(ground) * HOVER_HEIGHT, ground, false)
			return "Um drone apareceu! Cuidado!"
		end
	)
end

function EnemySystem.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, set in attackers do
			set[player] = nil
		end
		for _, drone in drones do
			if drone.target == player then
				drone.target = nil
			end
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < TICK then
			return
		end
		elapsed = 0
		local now = os.clock()
		tickGuard(now)
		local list = {}
		for _, drone in drones do
			table.insert(list, drone)
		end
		for _, drone in list do
			if drones[drone.model] == drone then
				tickDrone(drone, now)
			end
		end
	end)
end

return EnemySystem
