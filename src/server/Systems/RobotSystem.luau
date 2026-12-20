--!strict
-- The alien robots of the other planets and moons (the Earth has the
-- Escavador Colossal and its drones, in StorySystem and EnemySystem).
--
-- Each body in Robots/Catalog gets a few camps spread over its surface, away
-- from the landing spot (bodies you cannot land on get one camp around their
-- viewpoint). A camp wakes up when a player comes near: it spawns its squad
-- (plus a chief from level 4 on) and respawns fallen robots while someone
-- is around. With nobody near for a while, the camp goes back to sleep and
-- its robots vanish, so far away worlds cost nothing.
--
-- Robots are tagged Enemy (EnemyId "robo"), so the player's attacks,
-- health bars and damage numbers work as for the drones; CombatSystem
-- damages them through EnemySystem, and this system listens to
-- EnemySystem.damaged / died. The AI runs at 10 Hz and only moves the
-- targets of each robot's AlignPosition / AlignOrientation.
--
-- Every attack is announced: the remote "Robot.Fx" draws a line, a circle
-- or a ring on the ground for `telegraph` seconds before it lands, so a
-- player who watches can dodge (step aside, leave the circle, or jump over
-- a shockwave).
--
-- Remote "Robot.Fx" (RemoteEvent, server -> clients near the effect):
--   (kind: string, position: Vector3, other: Vector3?, size: number?,
--    duration: number?, color: Color3?) with kind
--   "aim" (a line from position to other), "beam" (a shot along it),
--   "circle" / "ring" (a warning on the ground at position, `other` = up,
--   `size` = radius), "boom" / "wave" (it lands), "dust" (digging).
--   Effects only, nothing to validate.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local ServerRoot = script.Parent.Parent
local Catalog = require(ServerRoot:WaitForChild("Robots"):WaitForChild("Catalog"))
local Looks = require(ServerRoot:WaitForChild("Robots"):WaitForChild("Looks"))
local Folders = require(ServerRoot:WaitForChild("Story"):WaitForChild("Folders"))
local Props = require(ServerRoot:WaitForChild("Story"):WaitForChild("Props"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local EnemySystem = require(script.Parent:WaitForChild("EnemySystem"))
local World = require(script.Parent:WaitForChild("World"))

-- Tuning
local TICK = 0.1 -- AI at 10 Hz
local CAMP_CHECK = 1 -- seconds between camp wake/sleep checks
local WAKE_RANGE = 170 -- a player this close to a camp wakes it up
local SLEEP_RANGE = 260 -- ...and it stays awake while someone is this close
local SLEEP_DELAY = 15 -- seconds with nobody near before a camp sleeps
local RESPAWN = 45 -- seconds before a fallen robot comes back
local CHIEF_RESPAWN = 90
local FIRST_ATTACK_DELAY = 1.5
local PATROL_RADIUS = 14
local LEASH = 80 -- robots never chase further than this from their camp
local CAMP_SPREAD = 75 -- studs from the landing spot to the first camp
local BOB = 0.5
local DIG_DEPTH = 2.5 -- burrowers hide this far under the ground
local EMERGE_RANGE = 6
local EXPOSED_TIME = 2.5 -- burrowers stay out this long after attacking
local DUST_EVERY = 0.35
local RECOVER = 0.5 -- pause after an attack
local BEAM_LENGTH = 70
local BEAM_WIDTH = 3 -- studs from the beam's line that still hit
local BOMB_RADIUS = 7
local SLAM_RADIUS = 10
local JUMP_CLEAR = 4.5 -- a root this high over the ground jumps the shockwave
local CHARGE_DISTANCE = 30
local CHARGE_SPEED = 60
local CHARGE_HIT = 4
local LEAP_RADIUS = 7
local LEAP_TIME = 0.55
local LEAP_ARC = 10
local FX_RANGE = 350 -- clients this far away do not get the effects
local MINERAL_CHANCE = 0.3 -- chance that a fallen robot drops a local mineral
local DEV_MAX = 12
-- More players near a camp: tougher robots (health when they spawn).
local HEALTH_PER_PLAYER = 0.25 -- each extra player: +25%
local CHIEF_HEALTH_PER_PLAYER = 0.5 -- the chief: +50%
local MAX_PLAYER_SCALE = 3
local PROVOKED_TIME = 6 -- seconds a robot hit from afar keeps after the attacker -- robots /robo can make at once

-- [attack] = { closest, farthest, preferred distance } to the target
local RANGES: { [string]: { number } } = {
	zap = { 0, 7, 3.5 },
	beam = { 8, 40, 20 },
	bomb = { 6, 40, 18 },
	charge = { 6, 28, 16 },
	slam = { 0, 8, 4 },
	leap = { 5, 30, 14 },
}

local RobotSystem = {}

type Slot = {
	chief: boolean,
	robot: Robot?,
	respawnAt: number,
}

type Camp = {
	bodyId: string,
	center: Vector3,
	home: Vector3, -- ground point the camp guards
	homeRadius: number, -- distance from the body's centre to `home`
	name: string,
	kind: Catalog.Kind,
	level: Catalog.Level,
	params: RaycastParams,
	slots: { Slot },
	active: boolean,
	lastNear: number,
	loose: boolean, -- made by /robo: no respawn, removed when it sleeps
}

type Robot = {
	model: Model,
	body: BasePart,
	alignPosition: AlignPosition,
	alignOrientation: AlignOrientation,
	parts: { BasePart },
	camp: Camp,
	slot: Slot,
	chief: boolean,
	size: number,
	damage: number,
	speed: number,
	state: string, -- "patrol" | "chase" | "windup" | "dash" | "air" | "recover" | "exposed" | "burrowed"
	target: Player?,
	attackIndex: number,
	attack: string?,
	aimFrom: Vector3?,
	aimTo: Vector3?,
	stateUntil: number,
	nextAttack: number,
	hit: { [Player]: boolean },
	buried: boolean,
	nextDust: number,
	facing: Vector3,
	phase: number,
	waypoint: Vector3?,
	waitUntil: number,
	lastPosition: Vector3?,
	provokedUntil: number, -- hit from afar: keeps chasing the attacker until then
}

local camps: { Camp } = {}
local robots: { [Model]: Robot } = {}
local fxRemote: RemoteEvent? = nil
local dustRemote: UnreliableRemoteEvent? = nil

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------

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

local function fx(
	kind: string,
	position: Vector3,
	other: Vector3?,
	size: number?,
	duration: number?,
	color: Color3?
)
	local remote = fxRemote
	if not remote then
		return
	end
	local dust = dustRemote
	for _, player in Players:GetPlayers() do
		local root = characterOf(player)
		if root and (root.Position - position).Magnitude <= FX_RANGE then
			-- Dust is frequent and harmless: it may get lost on the way.
			if kind == "dust" and dust then
				dust:FireClient(player, kind, position, other, size, duration, color)
			else
				remote:FireClient(player, kind, position, other, size, duration, color)
			end
		end
	end
end

local function upOf(camp: Camp, position: Vector3): Vector3
	local offset = position - camp.center
	return if offset.Magnitude > 1e-3 then offset.Unit else Vector3.yAxis
end

-- The ground under a point on the camp's body (toward its centre), or the
-- camp's own height when there is nothing below (around a viewpoint).
local function surface(camp: Camp, point: Vector3): Vector3
	local up = upOf(camp, point)
	local hit = Workspace:Raycast(point + up * 30, -up * 90, camp.params)
	if hit then
		return hit.Position
	end
	return camp.center + up * camp.homeRadius
end

local function ringPoint(camp: Camp, center: Vector3, minRadius: number, maxRadius: number): Vector3
	local up = upOf(camp, center)
	local first = VectorMath.anyPerpendicular(up)
	local second = up:Cross(first)
	local angle = math.random() * math.pi * 2
	local radius = minRadius + math.random() * (maxRadius - minRadius)
	return surface(camp, center + (first * math.cos(angle) + second * math.sin(angle)) * radius)
end

local function hoverHeight(robot: Robot, now: number, moving: boolean): number
	local kind = robot.camp.kind
	local half = robot.size / 2
	if robot.buried then
		return -(half + DIG_DEPTH)
	end
	if kind.move == "hover" then
		return kind.height * (if robot.chief then 1.25 else 1)
			+ half
			+ math.sin(now * 2 + robot.phase) * BOB
	end
	-- Walkers hop a little while they move.
	local hop = if moving then math.abs(math.sin(now * 7 + robot.phase)) * 0.7 else 0
	return half + 0.2 + hop
end

local function holdOver(robot: Robot, ground: Vector3, now: number, moving: boolean)
	robot.alignPosition.Position = ground
		+ upOf(robot.camp, ground) * hoverHeight(robot, now, moving)
end

local function setState(robot: Robot, state: string)
	if robot.state == state then
		return
	end
	robot.state = state
	robot.model:SetAttribute("State", state)
	-- See-through robots show themselves while they attack.
	if robot.camp.kind.look.ghost then
		local solid = state == "windup" or state == "dash" or state == "air"
		for _, part in robot.parts do
			local base = part:GetAttribute("BaseTransparency")
			local baseValue = if typeof(base) == "number" then base else 0
			part.Transparency = if solid then baseValue else 0.5 + baseValue * 0.5
		end
	end
end

local function hurt(robot: Robot, player: Player, scale: number?)
	if robot.hit[player] then
		return
	end
	local _, humanoid = characterOf(player)
	if humanoid then
		robot.hit[player] = true
		humanoid:TakeDamage(robot.damage * (scale or 1))
	end
end

-- Nothing of the body's ground between two points.
local function canSee(robot: Robot, from: Vector3, to: Vector3): boolean
	return Workspace:Raycast(from, to - from, robot.camp.params) == nil
end

-- Distance from a point to the segment a-b.
local function segmentDistance(point: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local length = ab:Dot(ab)
	if length < 1e-6 then
		return (point - a).Magnitude
	end
	local t = math.clamp((point - a):Dot(ab) / length, 0, 1)
	return (point - (a + ab * t)).Magnitude
end

----------------------------------------------------------------------------
-- Spawning and removing
----------------------------------------------------------------------------

local function removeRobot(robot: Robot, explode: boolean, drops: boolean)
	local model = robot.model
	if robots[model] ~= robot then
		return
	end
	robots[model] = nil
	local camp = robot.camp
	local slot = robot.slot
	slot.robot = nil
	slot.respawnAt = os.clock() + (if robot.chief then CHIEF_RESPAWN else RESPAWN)
	local position = robot.body.Position
	if explode then
		EnemySystem.effect("explode", position)
	end
	if drops then
		local folder = Folders.child("Drops")
		local count = if robot.chief then math.random(3, 4) else math.random(1, 2)
		local minerals = GameData.bodies[camp.bodyId] and GameData.bodies[camp.bodyId].minerals
		for index = 1, count do
			local ground = ringPoint(camp, position, 1, 3.5)
			local part = Props.scrap(ground, upOf(camp, ground), folder)
			-- The body's most common mineral (never a rare story one).
			local mineral = if minerals and #minerals > 0 then minerals[1] else nil
			local lucky = robot.chief and index == 1 or math.random() < MINERAL_CHANCE
			if mineral and lucky and GameData.isResource(mineral) then
				part.Name = mineral
				part.Color = GameData.colorOf(mineral)
				part:SetAttribute("Resource", mineral)
			end
		end
	end
	CollectionService:RemoveTag(model, Tags.Enemy)
	model:Destroy()
end

local function spawnRobot(camp: Camp, slot: Slot): Robot?
	local kind = camp.kind
	local level = camp.level
	local chief = slot.chief
	local ground = ringPoint(camp, camp.home, 3, PATROL_RADIUS)
	local up = upOf(camp, ground)
	local facing = VectorMath.anyPerpendicular(up)
	local size = kind.size * (if chief then Catalog.CHIEF_SIZE else 1)
	local start = ground + up * (size / 2 + math.max(kind.height, 1))
	local built = Looks.build(kind, VectorMath.lookAlong(start, facing, up), chief)
	local model = built.model
	local players = 0
	for _, player in Players:GetPlayers() do
		local root = characterOf(player)
		if root and (root.Position - camp.home).Magnitude <= SLEEP_RANGE then
			players += 1
		end
	end
	local perPlayer = if chief then CHIEF_HEALTH_PER_PLAYER else HEALTH_PER_PLAYER
	local crowd = math.min(1 + perPlayer * math.max(players - 1, 0), MAX_PLAYER_SCALE)
	local health = math.floor(level.health * (if chief then Catalog.CHIEF_HEALTH else 1) * crowd)
	model:SetAttribute("EnemyId", "robo")
	model:SetAttribute("RobotKind", kind.id)
	model:SetAttribute("RobotName", if chief then `Chefe {camp.name}` else camp.name)
	model:SetAttribute("RobotLevel", level.level)
	model:SetAttribute("Chief", chief)
	model:SetAttribute("BodyId", camp.bodyId)
	model:SetAttribute("Health", health)
	model:SetAttribute("MaxHealth", health)
	model:SetAttribute("State", "patrol")
	model.Parent = Folders.child("Robots")
	if built.body:CanSetNetworkOwnership() then
		built.body:SetNetworkOwner(nil)
	end
	local robot: Robot = {
		model = model,
		body = built.body,
		alignPosition = built.alignPosition,
		alignOrientation = built.alignOrientation,
		parts = built.parts,
		camp = camp,
		slot = slot,
		chief = chief,
		size = size,
		damage = level.damage * (if chief then Catalog.CHIEF_DAMAGE else 1),
		speed = kind.speed * level.speedScale,
		state = "patrol",
		target = nil,
		attackIndex = math.random(1, #kind.attacks),
		attack = nil,
		aimFrom = nil,
		aimTo = nil,
		stateUntil = 0,
		nextAttack = os.clock() + FIRST_ATTACK_DELAY,
		hit = {},
		buried = false,
		nextDust = 0,
		facing = facing,
		phase = math.random() * math.pi * 2,
		waypoint = nil,
		waitUntil = 0,
		lastPosition = nil,
		provokedUntil = 0,
	}
	robots[model] = robot
	slot.robot = robot
	CollectionService:AddTag(model, Tags.Enemy)
	EnemySystem.effect("spawn", start)
	return robot
end

----------------------------------------------------------------------------
-- Attacks
----------------------------------------------------------------------------

local function rangeOf(robot: Robot, attack: string): (number, number, number)
	local range = RANGES[attack] or RANGES.zap
	local extra = if attack == "zap" or attack == "slam" then robot.size / 2 else 0
	return range[1], range[2] + extra, range[3] + extra * 0.5
end

local function slamRadius(robot: Robot): number
	return SLAM_RADIUS * (if robot.chief then 1.4 else 1)
end

local function startAttack(robot: Robot, attack: string, targetRoot: BasePart, now: number)
	local camp = robot.camp
	local level = camp.level
	local from = robot.body.Position
	local accent = camp.kind.look.accent
	local telegraph = level.telegraph
	robot.attack = attack
	robot.hit = {}
	robot.stateUntil = now + telegraph
	robot.alignPosition.Position = from
	setState(robot, "windup")
	local target = targetRoot.Position
	if attack == "zap" then
		robot.aimTo = target
	elseif attack == "beam" then
		local direction = target - from
		local unit = if direction.Magnitude > 1e-3 then direction.Unit else robot.facing
		robot.aimFrom = from
		robot.aimTo = from + unit * BEAM_LENGTH
		fx("aim", from, robot.aimTo, 0.25, telegraph, accent)
	elseif attack == "bomb" or attack == "leap" then
		local center = surface(camp, target)
		robot.aimTo = center
		local radius = if attack == "bomb" then BOMB_RADIUS else LEAP_RADIUS
		fx("circle", center, upOf(camp, center), radius, telegraph, accent)
	elseif attack == "charge" then
		local up = upOf(camp, from)
		local flat = VectorMath.projectOnPlane(target - from, up)
		local unit = if flat.Magnitude > 0.1 then flat.Unit else robot.facing
		local ground = surface(camp, from + unit * CHARGE_DISTANCE)
		robot.aimFrom = from
		robot.aimTo = ground + upOf(camp, ground) * (from - surface(camp, from)).Magnitude
		robot.facing = unit
		fx("aim", from, robot.aimTo, robot.size * 0.6, telegraph, accent)
	elseif attack == "slam" then
		local center = surface(camp, from)
		robot.aimTo = center
		fx("ring", center, upOf(camp, center), slamRadius(robot), telegraph, accent)
	end
end

local function finishAttack(robot: Robot, now: number)
	robot.attack = nil
	robot.attackIndex = robot.attackIndex % #robot.camp.kind.attacks + 1
	robot.nextAttack = now + robot.camp.level.cooldown
	if robot.camp.kind.move == "burrow" then
		setState(robot, "exposed")
		robot.stateUntil = now + EXPOSED_TIME
	else
		setState(robot, "recover")
		robot.stateUntil = now + RECOVER
	end
end

-- Damages players in a circle on the ground; `jumpable` spares players
-- who are high enough in the air.
local function blast(robot: Robot, center: Vector3, radius: number, jumpable: boolean)
	local camp = robot.camp
	local up = upOf(camp, center)
	for _, player in Players:GetPlayers() do
		local root = characterOf(player)
		if root then
			local offset = root.Position - center
			local height = offset:Dot(up)
			local flat = (offset - up * height).Magnitude
			if flat <= radius and height >= -3 and height <= 8 then
				local airborne = jumpable
					and (root.Position - surface(camp, root.Position)).Magnitude > JUMP_CLEAR
				if not airborne then
					hurt(robot, player)
				end
			end
		end
	end
end

local function fire(robot: Robot, now: number)
	local camp = robot.camp
	local attack = robot.attack
	local from = robot.body.Position
	local accent = camp.kind.look.accent
	local aimTo = robot.aimTo or from
	if attack == "zap" then
		local root = characterOf(robot.target)
		local _, reach = rangeOf(robot, "zap")
		if root and (root.Position - from).Magnitude <= reach + 1.5 then
			hurt(robot, robot.target :: Player)
			EnemySystem.effect("zap", from, root.Position)
		else
			EnemySystem.effect("zap", from, from + robot.facing * 4)
		end
	elseif attack == "beam" then
		local start = robot.aimFrom or from
		fx("beam", start, aimTo, 0.9, 0.25, accent)
		for _, player in Players:GetPlayers() do
			local root = characterOf(player)
			if
				root
				and segmentDistance(root.Position, start, aimTo) <= BEAM_WIDTH
				and canSee(robot, start, root.Position)
			then
				hurt(robot, player)
			end
		end
	elseif attack == "bomb" then
		fx("boom", aimTo, upOf(camp, aimTo), BOMB_RADIUS, 0.5, accent)
		blast(robot, aimTo, BOMB_RADIUS, false)
	elseif attack == "slam" then
		local radius = slamRadius(robot)
		fx("wave", aimTo, upOf(camp, aimTo), radius, 0.45, accent)
		blast(robot, aimTo, radius, true)
	elseif attack == "charge" then
		setState(robot, "dash")
		robot.stateUntil = now + CHARGE_DISTANCE / CHARGE_SPEED + 0.15
		robot.alignPosition.MaxVelocity = CHARGE_SPEED
		robot.alignPosition.Position = aimTo
		return
	elseif attack == "leap" then
		setState(robot, "air")
		robot.stateUntil = now + LEAP_TIME
		local distance = (aimTo - from).Magnitude
		robot.alignPosition.MaxVelocity = math.max(distance / LEAP_TIME * 1.6, 30)
		robot.alignPosition.Position = (from + aimTo) / 2 + upOf(camp, aimTo) * LEAP_ARC
		return
	end
	finishAttack(robot, now)
end

----------------------------------------------------------------------------
-- AI
----------------------------------------------------------------------------

local function findTarget(robot: Robot, position: Vector3): Player?
	local best: Player? = nil
	local bestDistance = robot.camp.level.aggro * (if robot.chief then 1.2 else 1)
	for _, player in Players:GetPlayers() do
		local root = characterOf(player)
		if root then
			local distance = (root.Position - position).Magnitude
			if distance < bestDistance and (root.Position - robot.camp.home).Magnitude <= LEASH then
				best = player
				bestDistance = distance
			end
		end
	end
	return best
end

-- Moves along the ground toward `goal`.
local function steer(robot: Robot, goal: Vector3, speed: number, now: number)
	local camp = robot.camp
	local position = robot.body.Position
	local up = upOf(camp, position)
	local flat = VectorMath.projectOnPlane(goal - position, up)
	local distance = flat.Magnitude
	local step = position
	local moving = distance > 0.5
	if moving then
		step = position + flat.Unit * math.min(distance, speed * 0.6)
		robot.facing = flat.Unit
	end
	robot.alignPosition.MaxVelocity = speed
	holdOver(robot, surface(camp, step), now, moving)
end

local function emitDust(robot: Robot, now: number)
	if now < robot.nextDust then
		return
	end
	robot.nextDust = now + DUST_EVERY
	local ground = surface(robot.camp, robot.body.Position)
	fx("dust", ground, upOf(robot.camp, ground), robot.size * 0.6, nil, nil)
end

local function chase(robot: Robot, targetRoot: BasePart, now: number)
	local camp = robot.camp
	local kind = camp.kind
	local position = robot.body.Position
	local up = upOf(camp, position)
	local offset = targetRoot.Position - position
	local flat = VectorMath.projectOnPlane(offset, up)
	local toward = if flat.Magnitude > 0.1 then flat.Unit else robot.facing
	local distance = offset.Magnitude
	local attack = kind.attacks[robot.attackIndex]
	local closest, farthest, preferred = rangeOf(robot, attack)

	if kind.move == "burrow" then
		if not robot.buried then
			-- Dig in and go after the player underground.
			robot.buried = true
			setState(robot, "burrowed")
			fx("dust", surface(camp, position), up, robot.size, nil, nil)
		end
		emitDust(robot, now)
		local flatDistance = flat.Magnitude
		if flatDistance <= EMERGE_RANGE and now >= robot.nextAttack then
			-- Pop up right next to the player and attack.
			robot.buried = false
			local ground = surface(camp, position)
			fx("dust", ground, upOf(camp, ground), robot.size * 1.4, nil, nil)
			holdOver(robot, ground, now, false)
			robot.facing = toward
			startAttack(robot, attack, targetRoot, now)
			robot.alignPosition.Position = ground
				+ upOf(camp, ground) * hoverHeight(robot, now, false)
			return
		end
		steer(robot, targetRoot.Position, robot.speed * 1.2, now)
		robot.facing = toward
		return
	end

	setState(robot, "chase")
	local inRange = distance >= closest and distance <= farthest
	if inRange and now >= robot.nextAttack then
		local origin = position
		if attack ~= "beam" or canSee(robot, origin, targetRoot.Position) then
			robot.facing = toward
			startAttack(robot, attack, targetRoot, now)
			return
		end
	end
	local goal = targetRoot.Position - toward * preferred
	if attack == "beam" and inRange then
		-- No clear line: circle around the player.
		goal = position + toward:Cross(up) * 6
	end
	steer(robot, goal, robot.speed, now)
	robot.facing = toward
end

local function patrol(robot: Robot, now: number)
	local camp = robot.camp
	local position = robot.body.Position
	local up = upOf(camp, position)
	if robot.buried then
		-- Lost the player: come back up.
		robot.buried = false
		fx("dust", surface(camp, position), up, robot.size, nil, nil)
	end
	setState(robot, "patrol")
	local waypoint = robot.waypoint
	if waypoint and VectorMath.projectOnPlane(waypoint - position, up).Magnitude < 3 then
		robot.waypoint = nil
		waypoint = nil
		robot.waitUntil = now + 1 + math.random() * 2
	end
	if not waypoint and now >= robot.waitUntil then
		waypoint = ringPoint(camp, camp.home, 2, PATROL_RADIUS)
		robot.waypoint = waypoint
	end
	if waypoint then
		steer(robot, waypoint, robot.speed * 0.6, now)
	else
		robot.alignPosition.MaxVelocity = robot.speed
		holdOver(robot, surface(camp, position), now, false)
	end
end

local function tickRobot(robot: Robot, now: number)
	local body = robot.body
	if not body.Parent then
		removeRobot(robot, false, false)
		return
	end
	local camp = robot.camp
	local position = body.Position
	local up = upOf(camp, position)

	local state = robot.state
	if state == "windup" then
		if now >= robot.stateUntil then
			fire(robot, now)
		end
	elseif state == "dash" then
		-- Sweep from the last position, so a fast rush cannot skip a player.
		local last = robot.lastPosition or position
		for _, player in Players:GetPlayers() do
			local root = characterOf(player)
			if
				root
				and segmentDistance(root.Position, last, position)
					<= CHARGE_HIT + robot.size / 2
			then
				hurt(robot, player)
			end
		end
		if now >= robot.stateUntil then
			finishAttack(robot, now)
		end
	elseif state == "air" then
		local aimTo = robot.aimTo or position
		if now >= robot.stateUntil then
			fx("boom", aimTo, upOf(camp, aimTo), LEAP_RADIUS, 0.5, camp.kind.look.accent)
			blast(robot, aimTo, LEAP_RADIUS, false)
			holdOver(robot, aimTo, now, false)
			finishAttack(robot, now)
		elseif now >= robot.stateUntil - LEAP_TIME / 2 then
			robot.alignPosition.Position = aimTo + upOf(camp, aimTo) * (robot.size / 2)
		end
	elseif (state == "recover" or state == "exposed") and now < robot.stateUntil then
		robot.alignPosition.MaxVelocity = robot.speed
		holdOver(robot, surface(camp, position), now, false)
	else
		-- Keep the target while it is near the camp, else look around.
		local targetRoot = characterOf(robot.target)
		local aggro = camp.level.aggro * (if robot.chief then 1.2 else 1)
		if
			not targetRoot
			or (targetRoot.Position - camp.home).Magnitude > LEASH
			or (
				now >= robot.provokedUntil
				and (targetRoot.Position - position).Magnitude > aggro + 20
			)
		then
			robot.target = findTarget(robot, position)
			targetRoot = characterOf(robot.target)
		end
		if targetRoot then
			chase(robot, targetRoot, now)
		else
			patrol(robot, now)
		end
	end

	robot.lastPosition = position
	robot.alignOrientation.CFrame =
		VectorMath.lookAlong(Vector3.zero, VectorMath.tangent(robot.facing, up), up)
end

----------------------------------------------------------------------------
-- Camps
----------------------------------------------------------------------------

local function groundParams(model: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list: { Instance } = { Workspace.Terrain } -- terrain is only on the Earth (/robo)
	local ground = model:FindFirstChild("Ground")
	if ground then
		table.insert(list, ground)
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	return params
end

local function makeCamp(
	bodyId: string,
	center: Vector3,
	home: Vector3,
	params: RaycastParams,
	squad: Catalog.Squad,
	kind: Catalog.Kind,
	level: Catalog.Level,
	regular: number,
	loose: boolean
): Camp
	local slots: { Slot } = {}
	for _ = 1, regular do
		table.insert(slots, { chief = false, robot = nil, respawnAt = 0 })
	end
	if not loose and level.level >= Catalog.CHIEF_FROM_LEVEL then
		table.insert(slots, { chief = true, robot = nil, respawnAt = 0 })
	end
	local camp: Camp = {
		bodyId = bodyId,
		center = center,
		home = home,
		homeRadius = (home - center).Magnitude,
		name = squad.name,
		kind = kind,
		level = level,
		params = params,
		slots = slots,
		active = false,
		lastNear = 0,
		loose = loose,
	}
	table.insert(camps, camp)
	return camp
end

-- Camps of one body: spread around its landing spot, a walk away from it.
local function buildCamps(bodyId: string, squad: Catalog.Squad)
	local context = World.getContext(bodyId)
	local data = GameData.bodies[bodyId]
	local kind = Catalog.kinds[squad.kind]
	if not context or not data or not kind then
		warn(`[RobotSystem] no body or robot kind for {bodyId}`)
		return
	end
	local level = Catalog.level(data.chapter)
	local params = groundParams(context.model)
	local center = context.center

	if not data.walkable then
		-- One camp around the viewpoint (the giant planets and the Sun).
		local ground = context.model:FindFirstChild("Ground")
		local platform = ground and ground:FindFirstChild("Mirante")
		if platform and platform:IsA("BasePart") then
			local up = (platform.Position - center).Unit
			local home = platform.Position + up * (platform.Size.X / 2)
			-- Hovering kinds only: there is no ground to walk on.
			makeCamp(bodyId, center, home, params, squad, kind, level, 3, false)
		end
		return
	end

	local radius = context.radius
	local landing = context.model:GetAttribute("LandingDirection")
	local forward = if typeof(landing) == "Vector3" and landing.Magnitude > 0.5
		then landing.Unit
		else Vector3.yAxis
	local first = VectorMath.anyPerpendicular(forward)
	local second = forward:Cross(first)
	local count = math.clamp(math.floor(radius / 35) + 1, 1, 5)
	local regular = if radius < 30 then 2 else 3
	local startAngle = math.clamp(CAMP_SPREAD / radius, 0.8, 2.6)
	for index = 1, count do
		local angle = math.min(startAngle + (index - 1) * 0.4, 2.9)
		local around = index * 2.4
		local direction = forward * math.cos(angle)
			+ (first * math.cos(around) + second * math.sin(around)) * math.sin(angle)
		local home = World.groundAt(bodyId, direction) or (center + direction.Unit * radius)
		makeCamp(bodyId, center, home, params, squad, kind, level, regular, false)
	end
end

local function sleepCamp(camp: Camp)
	camp.active = false
	for _, slot in camp.slots do
		local robot = slot.robot
		if robot then
			removeRobot(robot, false, false)
		end
		slot.respawnAt = 0
	end
end

local function checkCamps(now: number)
	local roots: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local root = characterOf(player)
		if root then
			table.insert(roots, root.Position)
		end
	end
	for index = #camps, 1, -1 do
		local camp = camps[index]
		local range = if camp.active then SLEEP_RANGE else WAKE_RANGE
		local near = false
		for _, position in roots do
			if (position - camp.home).Magnitude <= range then
				near = true
				break
			end
		end
		if near then
			camp.lastNear = now
			camp.active = true
			for _, slot in camp.slots do
				if not slot.robot and now >= slot.respawnAt and not camp.loose then
					spawnRobot(camp, slot)
				end
			end
		elseif camp.active and now - camp.lastNear > SLEEP_DELAY then
			sleepCamp(camp)
			if camp.loose then
				table.remove(camps, index)
			end
		end
	end
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

local function devSpawn(player: Player, args: { string }): string?
	local root = characterOf(player)
	if not root then
		return "Você precisa estar no jogo."
	end
	local bodyPart = Gravity.dominantBody(root.Position)
	local bodyId = if bodyPart then bodyPart:GetAttribute("BodyId") else nil
	if typeof(bodyId) ~= "string" then
		return "Vá para perto de um planeta ou lua primeiro."
	end
	local context = World.getContext(bodyId)
	if not context then
		return "Não achei esse corpo."
	end
	local squad = Catalog.bodies[bodyId] or Catalog.bodies.moon
	local kindId = string.lower(args[1] or squad.kind)
	local kind = Catalog.kinds[kindId]
	if not kind then
		local names = {}
		for id in Catalog.kinds do
			table.insert(names, id)
		end
		table.sort(names)
		return "Tipos: " .. table.concat(names, ", ")
	end
	local data = GameData.bodies[bodyId]
	local chapter = tonumber(args[2] or "") or (if data then data.chapter else 2)
	local level = Catalog.level(chapter)
	local loose = 0
	for _, camp in camps do
		if camp.loose then
			loose += #camp.slots
		end
	end
	if loose >= DEV_MAX then
		return "Já tem robôs de teste demais. Afaste-se para eles sumirem."
	end
	local up = Gravity.upAt(root.Position, (root.Position - context.center).Unit)
	local forward = VectorMath.tangent(root.CFrame.LookVector, up)
	local home = root.Position + forward * 14
	local params = groundParams(context.model)
	local camp = makeCamp(
		bodyId,
		context.center,
		home,
		params,
		{ kind = kind.id, name = if squad.kind == kind.id then squad.name else `Robô {kind.id}` },
		kind,
		level,
		1,
		true
	)
	camp.home = surface(camp, home)
	camp.homeRadius = (camp.home - context.center).Magnitude
	camp.active = true
	camp.lastNear = os.clock()
	spawnRobot(camp, camp.slots[1])
	return `Um robô {kind.id} de nível {level.level} apareceu!`
end

local function listBodies(): string
	local lines = {}
	for bodyId, squad in Catalog.bodies do
		local data = GameData.bodies[bodyId]
		if data then
			table.insert(
				lines,
				{ data.chapter, `{data.name} (nível {data.chapter}): {squad.name}` }
			)
		end
	end
	table.sort(lines, function(a, b)
		return (a[1] :: number) < (b[1] :: number)
	end)
	local text = {}
	for _, line in lines do
		table.insert(text, line[2] :: string)
	end
	return table.concat(text, "\n")
end

function RobotSystem.init()
	fxRemote = Net.event("Robot.Fx")
	dustRemote = Net.unreliable("Robot.Dust")
	DevSystem.register(
		"robo",
		"cria um robô do planeta perto de você: /robo [tipo] [nível]",
		devSpawn
	)
	DevSystem.register(
		"robos",
		"lista os robôs de cada planeta e o nível",
		function(_player: Player, _args: { string }): string?
			return listBodies()
		end
	)
end

function RobotSystem.start()
	World.waitUntilReady()
	local bodies = 0
	for bodyId, squad in Catalog.bodies do
		buildCamps(bodyId, squad)
		bodies += 1
	end
	print(`[Robots] {#camps} camps on {bodies} bodies`)

	EnemySystem.damaged:Connect(function(model: Model, _amount: number, attacker: Player?)
		local robot = robots[model]
		if robot and attacker and characterOf(attacker) then
			-- Hit me? Now I chase you (even from far away, for a while).
			robot.target = attacker
			robot.provokedUntil = os.clock() + PROVOKED_TIME
		end
	end)
	EnemySystem.died:Connect(function(model: Model, _enemyId: string, _who: { Player })
		local robot = robots[model]
		if robot then
			removeRobot(robot, true, true)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, robot in robots do
			if robot.target == player then
				robot.target = nil
			end
			robot.hit[player] = nil
		end
	end)

	local elapsed = 0
	local campElapsed = CAMP_CHECK
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		campElapsed += dt
		if elapsed < TICK then
			return
		end
		elapsed = 0
		local now = os.clock()
		if campElapsed >= CAMP_CHECK then
			campElapsed = 0
			checkCamps(now)
		end
		local list = {}
		for _, robot in robots do
			table.insert(list, robot)
		end
		for _, robot in list do
			if robots[robot.model] == robot then
				tickRobot(robot, now)
			end
		end
	end)
end

return RobotSystem
