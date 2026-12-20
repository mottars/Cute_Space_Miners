--!strict
-- The story intro, one shared story per server:
--   "calma"      a normal day in the village;
--   "chegada"    the sky opens (a wormhole) and the Escavador Colossal comes
--                down into the forest valley;
--   "perfurando" it drills for Astralita: dark smoke, falling trees, hurt
--                animals and drones on guard. Its three power cores lose
--                their shields while no drone is near the robot;
--   "derrotado"  all cores are broken: it powers down and stays as a
--                landmark, scrap and Astralita are left behind and the
--                pollution fades out.
-- Every player has their own quest chain (QuestSystem), so the robot comes
-- back: COLOSSAL_RETURN seconds after a defeat, if a player on the server
-- still has to fight it (their QuestStep is one of RETURN_STEPS), the sky
-- opens again. Its cores get tougher with more players around the site.
-- The intro starts INTRO_DELAY seconds after the first character spawns, so
-- players see the peaceful village first.
--
-- Clients see the story through attributes (players who join mid-story see
-- the current state) and draw the effects themselves, see
-- Client/Controllers/StoryController. On Workspace.Story:
--   Stage, StageSince            the stage and the server time it started
--   SitePosition, SiteUp         where the robot stands
--   Pollution, PollutionRadius   haze strength 0..1, studs around the site
--   WormholeState                "open" | "closed"
--   WormholeCFrame, WormholeRadius, WormholeSince
-- On the robot (Workspace.Story.EscavadorColossal):
--   DescentFrom, DescentTo (CFrames), DescentStart, DescentDuration
--   LandedAt, DefeatedAt (server times, 0 = never), DrillSpinning, Powered
--
-- API: StorySystem.getStage(), StorySystem.stageChanged (Signal<string>),
--      StorySystem.stageIndex(stage?), StorySystem.getSite(),
--      StorySystem.setStage(stage),
--      StorySystem.defeated (Signal<{Player}>: who helped, on each defeat),
--      StorySystem.returnAt() (server time the robot may come back, 0 = no)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local StoryLib = script.Parent.Parent:WaitForChild("Story")
local Build = require(StoryLib:WaitForChild("Build"))
local Colossal = require(StoryLib:WaitForChild("Colossal"))
local Folders = require(StoryLib:WaitForChild("Folders"))
local Ground = require(StoryLib:WaitForChild("Ground"))
local Nature = require(StoryLib:WaitForChild("Nature"))
local Props = require(StoryLib:WaitForChild("Props"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local EnemySystem = require(script.Parent:WaitForChild("EnemySystem"))
local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))
local World = require(script.Parent:WaitForChild("World"))

-- Tuning
local INTRO_DELAY = 30 -- seconds after the first character spawns
local SITE_LATITUDE = 18 -- fallback landing site when the world has no marker
local SITE_LONGITUDE = -40
local WORMHOLE_RADIUS = 46
local WORMHOLE_MIN_HEIGHT = 140 -- studs above the site (high enough to see from the village)
local WORMHOLE_HEIGHT_FRACTION = 0.6 -- ...or this much of the Earth's radius
local WORMHOLE_TO_ROBOT = 4.5 -- seconds from the sky opening to the robot coming out
local DESCENT_TIME = 9
local LANDED_TO_DRILL = 3 -- seconds from landing to drilling (the wormhole closes)
local BODY_HEIGHT = 40 -- the robot's body centre above its feet
local FOOTPRINT_RADIUS = 30 -- trees under the robot fall when it lands
local POLLUTION_RADIUS = 90
local POLLUTION_RAMP = 20 -- seconds to reach full pollution
local POLLUTION_FADE = 60 -- seconds to clear after the defeat
local TREE_INTERVAL = 7 -- seconds between falling trees
local ANIMAL_INTERVAL = 3
local SHIELD_RADIUS = 30 -- a drone this close to the robot (on its head) keeps the shields up
local GUARD_DELAY = 3 -- seconds before the drones come out
local HEAD_HEIGHT = 22 -- guard posts: this far above the body's centre...
local HEAD_RING = 7 -- ...on a ring this wide
local SHIELD_CHECK = 0.25 -- seconds
local SHIELD_GRACE = 4 -- shields stay up while the first drones fly out
local NEARBY_RADIUS = 120 -- players this close to the site hear about the fight
local SHIELD_NOTICE_GAP = 10 -- seconds between shield messages
local DEFEAT_SCRAP_MIN = 4
local DEFEAT_SCRAP_MAX = 6
local VEIN_CRYSTALS = 4
local VEIN_STEP = 3 -- studs deeper for each crystal of the vein
local BURIED_DEPTH = 6 -- studs under the ground for the drill's Astralita
local COLOSSAL_RETURN = 180 -- seconds after a defeat before the robot can come back
-- Quest steps that need the robot up (see Story/Quests).
local RETURN_STEPS = { "derrotar_drones", "levar_sucata", "derrotar_colossal" }
local HELP_RADIUS = 120 -- players this close to the site at the defeat get the credit
local CORE_HEALTH_PER_PLAYER = 0.5 -- each extra player near the site: +50% core health
local CORE_HEALTH_MAX_SCALE = 3

local STAGES: { [string]: number } = {
	calma = 1,
	chegada = 2,
	perfurando = 3,
	derrotado = 4,
}

local StorySystem = {}

StorySystem.stageChanged = Signal.new() :: Signal.Signal<string>
-- Fires with every player who helped (broke a core or was near) on each defeat.
StorySystem.defeated = Signal.new() :: Signal.Signal<{ Player }>

local stage = "calma"
local folder: Folder? = nil
local sitePosition: Vector3? = nil
local siteUp = Vector3.yAxis
local siteLook = -Vector3.zAxis -- along the ground, toward the village
local robot: Colossal.Colossal? = nil
local extras: { Instance } = {} -- rubble, scrap piles, crystals
local sequence = 0 -- bumps on every stage change, to cancel the arrival
local autoIntro = true
local shieldsUp = true
local shieldGraceUntil = 0
local lastShieldNotice = -math.huge
local pollution = 0
local pollutionGoal = 0
local nextTreeAt = 0
local nextAnimalAt = 0
local defeatedAt = 0 -- os.clock() of the last defeat (0 = none)
local coreHelpers: { [Player]: boolean } = {} -- who damaged a core of this robot
local coreScale = 1 -- current core health multiplier (only grows per robot)

local setStage: (newStage: string) -> ()

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------

local function serverTime(): number
	return Workspace:GetServerTimeNow()
end

local function storyFolder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Folders.story()
	folder = created
	return created
end

local function setAttribute(name: string, value: any)
	storyFolder():SetAttribute(name, value)
end

local function getSite(): Vector3
	local site = sitePosition
	assert(site, "StorySystem: the landing site is not known yet")
	return site
end

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("PVInstance") then
		return instance:GetPivot().Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	end
	return nil
end

local function villagePosition(): Vector3
	local marker = CollectionService:GetTagged(Tags.VillageCenter)[1]
	local position = if marker then positionOf(marker) else nil
	return position or Ground.at(Vector3.yAxis)
end

-- The AlienLandingSite marker if the world has one, else a forest valley
-- spot at a fixed latitude and longitude.
local function resolveSite()
	local marker = CollectionService:GetTagged(Tags.AlienLandingSite)[1]
	local markerPosition = if marker then positionOf(marker) else nil
	local direction = if markerPosition
		then markerPosition - Ground.center()
		else Surface.directionFromLatLon(SITE_LATITUDE, SITE_LONGITUDE)
	local ground = Ground.at(direction)
	sitePosition = ground
	siteUp = Ground.up(ground)
	siteLook = VectorMath.tangent(villagePosition() - ground, siteUp)
	setAttribute("SitePosition", ground)
	setAttribute("SiteUp", siteUp)
	setAttribute("PollutionRadius", POLLUTION_RADIUS)
end

local function wormholeHeight(): number
	return math.max(WORMHOLE_MIN_HEIGHT, Ground.radius() * WORMHOLE_HEIGHT_FRACTION)
end

-- Where the robot stands: on the site, its eye looking at the village.
local function landingCFrame(): CFrame
	return VectorMath.lookAlong(getSite(), siteLook, siteUp)
end

local function notifyNearby(text: string, kind: string)
	local site = getSite()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") and (root.Position - site).Magnitude <= NEARBY_RADIUS then
			NotifySystem.send(player, text, kind)
		end
	end
end

----------------------------------------------------------------------------
-- The wormhole (drawn by the clients)
----------------------------------------------------------------------------

local function setWormhole(open: boolean)
	if open then
		local center = getSite() + siteUp * wormholeHeight()
		-- Tilted to face down toward the village, so it looks round from there.
		local toVillage = villagePosition() - center
		local combined = (if toVillage.Magnitude > 1 then toVillage.Unit else -siteUp) - siteUp
		local axis = if combined.Magnitude > 0.1 then combined.Unit else -siteUp
		setAttribute(
			"WormholeCFrame",
			VectorMath.lookAlong(center, VectorMath.anyPerpendicular(axis), axis)
		)
		setAttribute("WormholeRadius", WORMHOLE_RADIUS)
		setAttribute("WormholeSince", serverTime())
		setAttribute("WormholeState", "open")
	elseif storyFolder():GetAttribute("WormholeState") ~= "closed" then
		setAttribute("WormholeSince", serverTime())
		setAttribute("WormholeState", "closed")
	end
end

----------------------------------------------------------------------------
-- The robot
----------------------------------------------------------------------------

local function destroyRobot()
	local built = robot
	robot = nil
	if built then
		built.model:Destroy()
	end
	for _, extra in extras do
		extra:Destroy()
	end
	table.clear(extras)
end

local function buildRobot(): Colossal.Colossal
	table.clear(coreHelpers)
	coreScale = 1
	local built = Colossal.build(landingCFrame(), function(point: Vector3): Vector3?
		return Ground.below(point, 4, 40)
	end)
	local model = built.model
	model:SetAttribute("DescentStart", 0)
	model:SetAttribute("LandedAt", 0)
	model:SetAttribute("DefeatedAt", 0)
	model:SetAttribute("DrillSpinning", false)
	model:SetAttribute("Powered", true)
	return built
end

-- The robot standing on the site: the current one (a descent is cut short)
-- or a new one.
local function placeRobot(): Colossal.Colossal
	local built = robot
	if built and built.model.Parent then
		if built.model:GetAttribute("DescentStart") ~= 0 then
			-- The attribute goes first, so clients stop animating the descent
			-- before the final position reaches them.
			built.model:SetAttribute("DescentStart", 0)
			built.model:PivotTo(landingCFrame())
		end
		Build.setEnabled(built.thrusters, false)
		return built
	end
	destroyRobot()
	local fresh = buildRobot()
	fresh.model.Parent = storyFolder()
	robot = fresh
	return fresh
end

local function hatchPosition(): Vector3
	local built = robot
	return if built then built.hatch.WorldPosition else getSite() + siteUp * BODY_HEIGHT
end

-- Where the guard drones wait: a ring above the robot's head.
local function headPosts(): { Vector3 }
	local top = getSite() + siteUp * (BODY_HEIGHT + HEAD_HEIGHT)
	local across = VectorMath.anyPerpendicular(siteUp)
	local other = siteUp:Cross(across)
	local list = {}
	for index = 0, 4 do
		local angle = index * (2 * math.pi / 5)
		table.insert(list, top + (across * math.cos(angle) + other * math.sin(angle)) * HEAD_RING)
	end
	return list
end

-- What the fight leaves behind: scrap to pick up, scrap piles to mine and
-- the Astralita crystals the drill was after.
local function spawnWreck()
	local site = getSite()
	local parent = storyFolder()
	for index = 1, 3 do
		local ground = Ground.ring(site, 17 + math.random() * 4, index / 3 * math.pi * 2 + 1)
		table.insert(extras, Props.scrapPile(ground, Ground.up(ground), parent))
	end
	-- The Astralita the drill was after: a vein going down where the drill
	-- was boring, just beside the wreck. Dig down next to the drill to find it.
	local up = Ground.up(site)
	local angle = math.random() * math.pi * 2
	for index = 1, VEIN_CRYSTALS do
		local ground = Ground.ring(site, 6 + index * 0.5, angle + index * 0.5)
		local depth = BURIED_DEPTH + (index - 1) * VEIN_STEP
		table.insert(extras, Props.astralita(ground - up * depth, up, parent))
	end
	local drops = Folders.child("Drops")
	for _ = 1, math.random(DEFEAT_SCRAP_MIN, DEFEAT_SCRAP_MAX) do
		local ground = Ground.ring(site, 8 + math.random() * 20, math.random() * math.pi * 2)
		Props.scrap(ground, Ground.up(ground), drops)
	end
end

----------------------------------------------------------------------------
-- Stages
----------------------------------------------------------------------------

local function resetStory()
	EnemySystem.stopGuard()
	EnemySystem.clearDrones(false)
	destroyRobot()
	setWormhole(false)
	pollution = 0
	pollutionGoal = 0
	setAttribute("Pollution", 0)
	Nature.restoreTrees()
	shieldsUp = true
end

local function startDrilling()
	local current = robot
	if current and current.model:GetAttribute("Powered") == false then
		-- Back from "derrotado" (a test command): a brand new robot.
		destroyRobot()
	end
	local built = placeRobot()
	setWormhole(false)
	built.model:SetAttribute("Powered", true)
	built.model:SetAttribute("DrillSpinning", true)
	Build.setEnabled(built.smoke, true)
	Build.setEnabled(built.dust, true)
	for _, core in built.cores do
		if core:GetAttribute("Broken") ~= true then
			Colossal.setShielded(core, true)
			CollectionService:AddTag(core, Tags.Enemy)
		end
	end
	shieldsUp = true
	shieldGraceUntil = os.clock() + GUARD_DELAY + SHIELD_GRACE
	Nature.fellWithin(getSite(), FOOTPRINT_RADIUS)
	if #extras == 0 then
		table.insert(extras, Props.rubble(getSite(), siteUp, storyFolder()))
	end
	pollutionGoal = 1
	nextTreeAt = os.clock() + 2
	nextAnimalAt = os.clock() + 1
	EnemySystem.guard({
		center = getSite(),
		spawnPoint = hatchPosition,
		startDelay = GUARD_DELAY,
		posts = headPosts,
	})
	NotifySystem.sendAll(
		"O robô começou a perfurar! Os drones guardam a cabeça dele: chegue perto e eles atacam.",
		"warning"
	)
end

local function defeat()
	local built = placeRobot()
	EnemySystem.stopGuard()
	EnemySystem.clearDrones(true)
	setWormhole(false)
	pollutionGoal = 0
	if built.model:GetAttribute("Powered") == false then
		return
	end
	for _, core in built.cores do
		CollectionService:RemoveTag(core, Tags.Enemy)
		if core:GetAttribute("Broken") ~= true then
			Colossal.breakCore(core)
		end
	end
	built.model:SetAttribute("DrillSpinning", false)
	built.model:SetAttribute("Powered", false)
	built.model:SetAttribute("DefeatedAt", serverTime())
	Colossal.powerDown(built)
	EnemySystem.effect("core", built.body:GetPivot().Position)
	spawnWreck()
	defeatedAt = os.clock()
	setAttribute("ReturnAt", serverTime() + COLOSSAL_RETURN)
	local helpers: { Player } = {}
	local site = getSite()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local near = root ~= nil
			and root:IsA("BasePart")
			and (root.Position - site).Magnitude <= HELP_RADIUS
		if coreHelpers[player] or near then
			table.insert(helpers, player)
		end
	end
	table.clear(coreHelpers)
	StorySystem.defeated:Fire(helpers)
	NotifySystem.sendAll("Vocês derrotaram o Escavador Colossal!", "good")
	NotifySystem.sendAll(
		"O robô estava cavando atrás de algo que brilha... Cave ao lado da broca! ⛏️",
		"science"
	)
end

-- The arrival: the sky opens, the robot comes down, lands, and drills.
local function runArrival(id: number)
	setWormhole(true)
	task.wait(WORMHOLE_TO_ROBOT)
	if sequence ~= id then
		return
	end

	destroyRobot()
	local built = buildRobot()
	local model = built.model
	local land = landingCFrame()
	local from = land + siteUp * (wormholeHeight() - BODY_HEIGHT)
	model:PivotTo(from)
	model:SetAttribute("DescentFrom", from)
	model:SetAttribute("DescentTo", land)
	model:SetAttribute("DescentDuration", DESCENT_TIME)
	model:SetAttribute("DescentStart", serverTime())
	Build.setEnabled(built.thrusters, true)
	model.Parent = storyFolder()
	robot = built
	NotifySystem.sendAll("Tem alguma coisa saindo do buraco no céu!", "warning")

	task.wait(DESCENT_TIME)
	if sequence ~= id then
		return
	end
	model:PivotTo(land)
	Build.setEnabled(built.thrusters, false)
	model:SetAttribute("LandedAt", serverTime())
	Nature.fellWithin(getSite(), FOOTPRINT_RADIUS)
	NotifySystem.sendAll("Um robô gigante pousou no vale da floresta!", "bad")

	task.wait(LANDED_TO_DRILL)
	if sequence ~= id then
		return
	end
	setStage("perfurando")
end

setStage = function(newStage: string)
	if STAGES[newStage] == nil or sitePosition == nil then
		return
	end
	sequence += 1
	local id = sequence
	stage = newStage
	if newStage ~= "derrotado" then
		setAttribute("ReturnAt", 0)
	end
	setAttribute("Stage", newStage)
	setAttribute("StageSince", serverTime())
	if newStage == "calma" then
		resetStory()
	elseif newStage == "chegada" then
		resetStory()
		task.spawn(runArrival, id)
	elseif newStage == "perfurando" then
		startDrilling()
	else
		defeat()
	end
	StorySystem.stageChanged:Fire(newStage)
end

----------------------------------------------------------------------------
-- While drilling: shields, nature and pollution
----------------------------------------------------------------------------

local function playersNearSite(radius: number): number
	local site = getSite()
	local count = 0
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") and (root.Position - site).Magnitude <= radius then
			count += 1
		end
	end
	return count
end

-- More players near the fight: tougher cores. Only grows, keeping the
-- damage already done in proportion.
local function updateCoreHealth()
	local built = robot
	if stage ~= "perfurando" or not built then
		return
	end
	local players = playersNearSite(HELP_RADIUS)
	local scale =
		math.min(1 + CORE_HEALTH_PER_PLAYER * math.max(players - 1, 0), CORE_HEALTH_MAX_SCALE)
	if scale <= coreScale then
		return
	end
	local factor = scale / coreScale
	coreScale = scale
	for _, core in built.cores do
		local health = core:GetAttribute("Health")
		local maxHealth = core:GetAttribute("MaxHealth")
		if
			core:GetAttribute("Broken") ~= true
			and typeof(health) == "number"
			and typeof(maxHealth) == "number"
		then
			core:SetAttribute("MaxHealth", math.floor(maxHealth * factor))
			core:SetAttribute("Health", math.floor(health * factor))
		end
	end
	notifyNearby("Mais gente chegou: os núcleos ficaram mais fortes!", "warning")
end

local function someoneNeedsRobot(): boolean
	for _, player in Players:GetPlayers() do
		local step = player:GetAttribute("QuestStep")
		if typeof(step) == "string" and table.find(RETURN_STEPS, step) then
			return true
		end
	end
	return false
end

-- After a defeat the robot stays down for a while; then, if someone still
-- needs to fight it, the sky opens again.
local function checkReturn()
	if stage ~= "derrotado" or defeatedAt == 0 then
		return
	end
	if os.clock() - defeatedAt < COLOSSAL_RETURN or not someoneNeedsRobot() then
		return
	end
	NotifySystem.sendAll(
		"O céu está se abrindo de novo! Outro Escavador está chegando!",
		"warning"
	)
	setStage("chegada")
end

local function updateShields()
	local built = robot
	if stage ~= "perfurando" or not built or os.clock() < shieldGraceUntil then
		return
	end
	local site = getSite()
	local points = { site + siteUp * 8, site + siteUp * BODY_HEIGHT }
	for _, core in built.cores do
		local ball = core.PrimaryPart
		if ball and core:GetAttribute("Broken") ~= true then
			table.insert(points, ball.Position)
		end
	end
	local guarded = EnemySystem.dronesNear(points, SHIELD_RADIUS) > 0
	if guarded == shieldsUp then
		return
	end
	shieldsUp = guarded
	for _, core in built.cores do
		Colossal.setShielded(core, guarded)
	end
	local clock = os.clock()
	if clock - lastShieldNotice >= SHIELD_NOTICE_GAP then
		lastShieldNotice = clock
		if guarded then
			notifyNearby("Os drones estão protegendo os núcleos!", "warning")
		else
			notifyNearby("Os escudos caíram! Ataque os núcleos brilhantes!", "good")
		end
	end
end

local STRAY_HURT_INTERVAL = 20 -- seconds between hurt animals for late quest players
local STRAY_HURT_RADIUS = 60
local nextStrayHurtAt = 0

-- Outside the drilling, a player on the "heal the animals" quest step still
-- needs hurt animals, or the step could never be finished.
local function hurtAnimalsForQuest()
	local clock = os.clock()
	if clock < nextStrayHurtAt then
		return
	end
	nextStrayHurtAt = clock + STRAY_HURT_INTERVAL
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if
			player:GetAttribute("QuestStep") == "curar_animais"
			and root
			and root:IsA("BasePart")
		then
			Nature.hurtAnimals(root.Position, STRAY_HURT_RADIUS)
		end
	end
end

local DRILL_HURT_RADIUS = 16 -- studs from the drill bit
local DRILL_DAMAGE = 10
local DRILL_HURT_GAP = 0.75 -- seconds between hits on the same player
local DRILL_PUSH = 70 -- studs/s, throws the player away from the drill
local drillHitAt: { [Player]: number } = {}

-- The spinning drill hurts and pushes away anyone who gets too close.
local function updateDrillDanger()
	local built = robot
	if stage ~= "perfurando" or not built then
		return
	end
	local hub = built.drill.PrimaryPart
	if not hub then
		return
	end
	local drillPosition = hub.Position
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
			continue
		end
		local offset = root.Position - drillPosition
		if offset.Magnitude > DRILL_HURT_RADIUS or now < (drillHitAt[player] or 0) then
			continue
		end
		drillHitAt[player] = now + DRILL_HURT_GAP
		humanoid:TakeDamage(DRILL_DAMAGE)
		local away = if offset.Magnitude > 0.1 then offset.Unit else Vector3.yAxis
		root.AssemblyLinearVelocity += away * DRILL_PUSH
		NotifySystem.send(player, "Cuidado! A broca machuca!", "warning")
	end
end

Players.PlayerRemoving:Connect(function(player: Player)
	drillHitAt[player] = nil
	coreHelpers[player] = nil
end)

local function updateNature()
	if stage ~= "perfurando" then
		hurtAnimalsForQuest()
		return
	end
	local clock = os.clock()
	local site = getSite()
	if clock >= nextTreeAt then
		nextTreeAt = clock + TREE_INTERVAL
		Nature.fellNext(site, POLLUTION_RADIUS)
	end
	if clock >= nextAnimalAt then
		nextAnimalAt = clock + ANIMAL_INTERVAL
		-- The poisoned area grows with the pollution.
		Nature.hurtAnimals(site, POLLUTION_RADIUS * math.max(pollution, 0.25))
	end
end

local function updatePollution(dt: number)
	if pollution == pollutionGoal then
		return
	end
	if pollutionGoal > pollution then
		pollution = math.min(pollution + dt / POLLUTION_RAMP, pollutionGoal)
	else
		pollution = math.max(pollution - dt / POLLUTION_FADE, pollutionGoal)
	end
	setAttribute("Pollution", math.floor(pollution * 100 + 0.5) / 100)
end

local function onEnemyDied(model: Model, enemyId: string, attackers: { Player })
	local built = robot
	if enemyId ~= "nucleo" or not built or not table.find(built.cores, model) then
		return
	end
	for _, player in attackers do
		coreHelpers[player] = true
	end
	Colossal.breakCore(model)
	local ball = model.PrimaryPart
	if ball then
		EnemySystem.effect("core", ball.Position)
	end
	local left = 0
	for _, core in built.cores do
		if core:GetAttribute("Broken") ~= true then
			left += 1
		end
	end
	if left == 0 then
		if stage == "perfurando" then
			setStage("derrotado")
		end
	elseif left == 1 then
		notifyNearby("Um núcleo quebrou! Falta só mais um!", "good")
	else
		notifyNearby(`Um núcleo quebrou! Faltam {left}.`, "good")
	end
end

----------------------------------------------------------------------------
-- Public API and lifecycle
----------------------------------------------------------------------------

function StorySystem.getStage(): string
	return stage
end

-- 1 = calma, 2 = chegada, 3 = perfurando, 4 = derrotado (0 if unknown).
function StorySystem.stageIndex(name: string?): number
	return STAGES[name or stage] or 0
end

-- The robot's landing spot on the ground and the "up" there (nil until
-- the world is ready).
function StorySystem.getSite(): (Vector3?, Vector3)
	return sitePosition, siteUp
end

-- Server time when a defeated robot may come back (0 when it is not down).
function StorySystem.returnAt(): number
	local value = storyFolder():GetAttribute("ReturnAt")
	return if typeof(value) == "number" then value else 0
end

-- Jumps to a stage (test commands). Stops the automatic intro.
function StorySystem.setStage(newStage: string)
	autoIntro = false
	setStage(newStage)
end

local function waitForFirstCharacter()
	while true do
		for _, player in Players:GetPlayers() do
			if player.Character then
				return
			end
		end
		task.wait(1)
	end
end

function StorySystem.init()
	local story = storyFolder()
	story:SetAttribute("Stage", stage)
	story:SetAttribute("StageSince", 0)
	story:SetAttribute("Pollution", 0)
	story:SetAttribute("PollutionRadius", POLLUTION_RADIUS)
	story:SetAttribute("WormholeState", "closed")
	story:SetAttribute("ReturnAt", 0)

	DevSystem.register(
		"historia",
		"muda a história: calma, chegada, perfurando ou derrotado",
		function(_player: Player, args: { string }): string?
			local wanted = args[1]
			if wanted == nil then
				return `A história está em "{stage}". Use: /historia calma | chegada | perfurando | derrotado`
			end
			if STAGES[wanted] == nil then
				return "Use: /historia calma | chegada | perfurando | derrotado"
			end
			if sitePosition == nil then
				return "O mundo ainda está carregando..."
			end
			StorySystem.setStage(wanted)
			return `História: {wanted}`
		end
	)
end

function StorySystem.start()
	World.waitUntilReady()
	resolveSite()
	Nature.start()
	EnemySystem.died:Connect(onEnemyDied)

	local shieldTimer = 0
	local slowTimer = 0
	RunService.Heartbeat:Connect(function(dt: number)
		shieldTimer += dt
		if shieldTimer >= SHIELD_CHECK then
			shieldTimer = 0
			updateShields()
			updateDrillDanger()
		end
		slowTimer += dt
		if slowTimer >= 1 then
			updatePollution(slowTimer)
			slowTimer = 0
			updateNature()
			updateCoreHealth()
			checkReturn()
		end
	end)

	waitForFirstCharacter()
	task.wait(INTRO_DELAY)
	if autoIntro and stage == "calma" then
		setStage("chegada")
	end
end

return StorySystem
