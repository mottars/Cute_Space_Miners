--!strict
-- Player attacks, decided on the server.
--
-- The client plays the swing and sends "Combat.Attack" with where its
-- camera looks (a unit vector). The server checks the cooldown and that the
-- attacker is alive, reads the equipped weapon's stats from items.json
-- (bare hands do BARE_HANDS_DAMAGE) and picks the target itself:
--   * melee: the best enemy within MELEE_RANGE studs in a ~100 degree cone
--     in front of the character (the camera aim only turns the cone a
--     little, it can never point it behind the character);
--   * ranged ("ranged": true): the enemy closest to the aim line within
--     RANGED_RANGE studs, with nothing solid in between.
-- Weapons with "stun": true stun drones for STUN_TIME seconds; every hit
-- knocks drones back a little. Hits are broadcast on "Combat.Hit" so all
-- clients draw sparks, damage numbers and a flash.
--
-- API: CombatSystem.damage(target, amount, attacker?) -> result

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local StoryLib = script.Parent.Parent:WaitForChild("Story")
local Folders = require(StoryLib:WaitForChild("Folders"))
local Ground = require(StoryLib:WaitForChild("Ground"))
local Optional = require(StoryLib:WaitForChild("Optional"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local EnemySystem = require(script.Parent:WaitForChild("EnemySystem"))

local COOLDOWN = 0.45 -- seconds between attacks
local BARE_HANDS_DAMAGE = 5
local MELEE_RANGE = 9 -- studs from the character to the enemy's surface
local MELEE_HALF_ANGLE = math.rad(50) -- a ~100 degree cone
local MELEE_HEIGHT = 9 -- how far above or below the character it reaches
local AIM_TURN = math.rad(55) -- the aim can turn the swing this much from facing
local POINT_BLANK = 3 -- this close, the angle does not matter
local RANGED_RANGE = 80
local RANGED_ASSIST = math.rad(5) -- extra angle around a target that still counts
local STUN_TIME = 1.5
local MELEE_KNOCKBACK = 16
local RANGED_KNOCKBACK = 6

local CombatSystem = {}

local attackRemote: RemoteEvent
local hitRemote: UnreliableRemoteEvent
local allowedAt: { [Player]: number } = {}
local canAttack = Net.rateLimiter(6)

local function isFinite(vector: Vector3): boolean
	for _, value in { vector.X, vector.Y, vector.Z } do
		if value ~= value or value == math.huge or value == -math.huge then
			return false
		end
	end
	return true
end

local function aliveCharacter(player: Player): (BasePart?, Humanoid?)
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

-- Damage and flags of what the player holds.
local function weaponOf(player: Player): (number, boolean, boolean)
	local itemId = Optional.equipped(player)
	local item = if itemId then GameData.items[itemId] else nil
	local damage = if item then item.stats.damage else nil
	if item and damage and damage > 0 then
		return damage, item.stats.ranged == true, item.stats.stun == true
	end
	return BARE_HANDS_DAMAGE, false, false
end

-- Nothing solid (terrain, buildings) between two points. Characters and the
-- story's own models (drones, the robot) never block.
local function clearLine(from: Vector3, to: Vector3): boolean
	local offset = to - from
	if offset.Magnitude < 0.5 then
		return true
	end
	local ignore: { Instance } = { Folders.story() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	return Workspace:Raycast(from, offset, params) == nil
end

-- Turns `facing` toward `aim` (both along the ground) by at most `maxAngle`.
local function turnToward(facing: Vector3, aim: Vector3, up: Vector3, maxAngle: number): Vector3
	local angle = math.acos(math.clamp(facing:Dot(aim), -1, 1))
	if angle <= maxAngle then
		return aim
	end
	local sign = if up:Dot(facing:Cross(aim)) >= 0 then 1 else -1
	return CFrame.fromAxisAngle(up, sign * maxAngle):VectorToWorldSpace(facing)
end

local function enemies(): { Model }
	local list = {}
	for _, instance in CollectionService:GetTagged(Tags.Enemy) do
		if instance:IsA("Model") and instance:IsDescendantOf(Workspace) then
			table.insert(list, instance)
		end
	end
	return list
end

local function meleeTarget(root: BasePart, aim: Vector3): Model?
	local origin = root.Position
	-- "Up" from whatever body the player stands on (not only the Earth).
	local up = Gravity.upAt(origin, Ground.up(origin))
	local facing = VectorMath.tangent(root.CFrame.LookVector, up)
	local flatAim = VectorMath.tangent(aim, up)
	local swing = if flatAim.Magnitude > 0.5
		then turnToward(facing, flatAim, up, AIM_TURN)
		else facing

	local best: Model? = nil
	local bestScore = math.huge
	for _, model in enemies() do
		local position = EnemySystem.positionOf(model)
		local offset = position - origin
		local height = offset:Dot(up)
		local flat = offset - up * height
		local reach = offset.Magnitude - EnemySystem.radiusOf(model)
		if reach <= MELEE_RANGE and math.abs(height) <= MELEE_HEIGHT then
			local angle = if flat.Magnitude > 1e-3
				then math.acos(math.clamp(flat.Unit:Dot(swing), -1, 1))
				else 0
			if
				(angle <= MELEE_HALF_ANGLE or reach <= POINT_BLANK) and clearLine(origin, position)
			then
				local score = reach + angle * 4
				if score < bestScore then
					best = model
					bestScore = score
				end
			end
		end
	end
	return best
end

local function rangedTarget(origin: Vector3, aim: Vector3): Model?
	local best: Model? = nil
	local bestAngle = math.huge
	for _, model in enemies() do
		local position = EnemySystem.positionOf(model)
		local offset = position - origin
		local distance = offset.Magnitude
		if distance > 0.5 and distance - EnemySystem.radiusOf(model) <= RANGED_RANGE then
			local angle = math.acos(math.clamp(offset.Unit:Dot(aim), -1, 1))
			local allowed = math.atan(EnemySystem.radiusOf(model) / distance) + RANGED_ASSIST
			if angle <= allowed and angle < bestAngle and clearLine(origin, position) then
				best = model
				bestAngle = angle
			end
		end
	end
	return best
end

local function broadcast(
	target: Model,
	position: Vector3,
	amount: number,
	result: string,
	from: Vector3?
)
	hitRemote:FireAllClients(target, position, amount, result, from)
end

----------------------------------------------------------------------------
-- API
----------------------------------------------------------------------------

-- Damages an enemy (tag Enemy) or a character. Returns "hit", "killed",
-- "blocked" (a shield) or "ignored".
function CombatSystem.damage(target: Model, amount: number, attacker: Player?): string
	if amount ~= amount or amount <= 0 or amount == math.huge then
		return "ignored"
	end
	if CollectionService:HasTag(target, Tags.Enemy) then
		local result, position = EnemySystem.damage(target, amount, attacker)
		if position and result ~= "ignored" then
			broadcast(target, position, if result == "blocked" then 0 else amount, result, nil)
		end
		return result
	end
	local humanoid = target:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid:TakeDamage(amount)
		local result = if humanoid.Health <= 0 then "killed" else "hit"
		broadcast(target, target:GetPivot().Position, amount, result, nil)
		return result
	end
	return "ignored"
end

local function onAttack(player: Player, aimValue: unknown)
	if not canAttack(player) then
		return
	end
	if typeof(aimValue) ~= "Vector3" or not isFinite(aimValue) then
		return
	end
	local length = aimValue.Magnitude
	if length < 0.5 or length > 1.5 then
		return
	end
	local aim = aimValue.Unit

	local now = os.clock()
	local nextAt = allowedAt[player] or 0
	-- A little early is fine (network jitter); a fast stream of attacks is not.
	if now + COOLDOWN * 0.25 < nextAt then
		return
	end
	allowedAt[player] = math.max(nextAt, now) + COOLDOWN

	local root = aliveCharacter(player)
	if not root then
		return
	end
	local damage, ranged, stun = weaponOf(player)
	local origin = root.Position + Gravity.upAt(root.Position, Ground.up(root.Position)) * 1.5
	local target = if ranged then rangedTarget(origin, aim) else meleeTarget(root, aim)
	if not target then
		return
	end

	local result, position = EnemySystem.damage(target, damage, player)
	if result == "ignored" or not position then
		return
	end
	broadcast(
		target,
		position,
		if result == "blocked" then 0 else damage,
		result,
		if ranged then origin else nil
	)
	if result == "hit" then
		if stun then
			EnemySystem.stun(target, STUN_TIME)
		end
		local push = if ranged then aim else position - root.Position
		EnemySystem.knockback(target, push, if ranged then RANGED_KNOCKBACK else MELEE_KNOCKBACK)
	end
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function CombatSystem.init()
	attackRemote = Net.event("Combat.Attack")
	hitRemote = Net.unreliable("Combat.Hit")

	DevSystem.register(
		"dano",
		"tira vida de você (para testar): /dano 30",
		function(player: Player, args: { string }): string?
			local amount = tonumber(args[1] or "") or 30
			amount = math.clamp(math.floor(amount), 1, 1000)
			local character = player.Character
			local _, humanoid = aliveCharacter(player)
			if not character or not humanoid then
				return "Você precisa estar no jogo."
			end
			CombatSystem.damage(character, amount, nil)
			return `Ai! -{amount} de vida.`
		end
	)
end

function CombatSystem.start()
	attackRemote.OnServerEvent:Connect(onAttack)
	Players.PlayerRemoving:Connect(function(player: Player)
		allowedAt[player] = nil
	end)
end

return CombatSystem
