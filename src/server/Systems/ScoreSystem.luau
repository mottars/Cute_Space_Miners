--!strict
-- Points (⭐) for how far each player has come, shown in the Roblox player
-- list (leaderstats: Pontos, Ciências, Lugares), so everyone on the server
-- can see who is further along.
--
-- Each thing scores once per player (a key in `awarded`):
--   a science learned                 10 + 10 × tier
--   the first time an item is made    5 + 5 × tier
--   a quest step completed            25
--   a new body visited (not the Earth) 25 × chapter
--   a new biome of the Earth          10
--   the first drone, the first robot of each body, its chief
--   the Escavador Colossal            100 the first time, 25 for helping again
--
-- Saved with the rest of the progress (SaveSystem), so a key scored in an
-- earlier session does not score again.
--
-- API: ScoreSystem.award(player, key, points, reason) -> boolean (once per key),
--      ScoreSystem.add(player, points, reason), ScoreSystem.get(player) -> number,
--      ScoreSystem.changed (Signal<Player, number>),
--      ScoreSystem.exportSave(player) / importSave(player, data) (SaveSystem)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Tags = require(Shared:WaitForChild("Tags"))

local CraftingSystem = require(script.Parent:WaitForChild("CraftingSystem"))
local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local EnemySystem = require(script.Parent:WaitForChild("EnemySystem"))
local KnowledgeSystem = require(script.Parent:WaitForChild("KnowledgeSystem"))
local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))
local QuestSystem = require(script.Parent:WaitForChild("QuestSystem"))
local StorySystem = require(script.Parent:WaitForChild("StorySystem"))
local World = require(script.Parent:WaitForChild("World"))

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local SaveData = require(Gameplay:WaitForChild("SaveData"))

-- Tuning
local SCIENCE_BASE = 10
local SCIENCE_PER_TIER = 10
local ITEM_BASE = 5
local ITEM_PER_TIER = 5
local QUEST_STEP = 25
local BODY_PER_CHAPTER = 25
local BIOME = 10
local FIRST_DRONE = 10
local FIRST_ROBOT = 15 -- per body
local FIRST_CHIEF = 40 -- per body
local COLOSSAL_FIRST = 100
local COLOSSAL_AGAIN = 25
local PLACE_CHECK = 2 -- seconds between "where is everyone" checks
local SURFACE_MARGIN = 40 -- studs over a body's radius that count as being there
local VIEWPOINT_RANGE = 40 -- studs from a viewpoint (bodies with no ground)

local BIOME_NAMES: { [string]: string } = {
	ocean = "Mar",
	beach = "Praia",
	meadow = "Campo",
	forest = "Floresta",
	valley = "Vale",
	desert = "Deserto",
	mountain = "Montanhas",
	snow = "Gelo polar",
	volcano = "Vulcão",
	village = "Vila",
}

type State = {
	points: number,
	places: number,
	awarded: { [string]: boolean },
	stats: Folder,
}

local ScoreSystem = {}

ScoreSystem.changed = Signal.new() :: Signal.Signal<Player, number>

local states: { [Player]: State } = {}

local function intValue(name: string, parent: Instance): IntValue
	local value = Instance.new("IntValue")
	value.Name = name
	value.Value = 0
	value.Parent = parent
	return value
end

local function setStat(state: State, name: string, value: number)
	local stat = state.stats:FindFirstChild(name)
	if stat and stat:IsA("IntValue") then
		stat.Value = value
	end
end

local function addPoints(player: Player, state: State, points: number, reason: string)
	if points <= 0 then
		return
	end
	state.points += points
	setStat(state, "Pontos", state.points)
	player:SetAttribute("Score", state.points)
	NotifySystem.send(player, `+{points} ⭐ {reason}`, "good")
	ScoreSystem.changed:Fire(player, state.points)
end

function ScoreSystem.award(player: Player, key: string, points: number, reason: string): boolean
	local state = states[player]
	if not state or state.awarded[key] then
		return false
	end
	state.awarded[key] = true
	addPoints(player, state, points, reason)
	return true
end

function ScoreSystem.add(player: Player, points: number, reason: string)
	local state = states[player]
	if state then
		addPoints(player, state, points, reason)
	end
end

function ScoreSystem.get(player: Player): number
	local state = states[player]
	return if state then state.points else 0
end

----------------------------------------------------------------------------
-- Places
----------------------------------------------------------------------------

local function visitPlace(player: Player, key: string, points: number, name: string)
	local state = states[player]
	if not state or state.awarded[key] then
		return
	end
	state.places += 1
	setStat(state, "Lugares", state.places)
	ScoreSystem.award(player, key, points, `Lugar novo: {name}`)
end

local function viewpointOf(bodyId: string): BasePart?
	local model = World.getBodyModel(bodyId)
	local ground = model and model:FindFirstChild("Ground")
	local platform = ground and ground:FindFirstChild("Mirante")
	return if platform and platform:IsA("BasePart") then platform else nil
end

-- The body the player stands on (or right over), if any.
local function bodyAt(position: Vector3): (string?, BasePart?)
	for _, part in CollectionService:GetTagged(Tags.GravityBody) do
		if not part:IsA("BasePart") then
			continue
		end
		local bodyId = part:GetAttribute("BodyId")
		local radius = part:GetAttribute("Radius")
		if typeof(bodyId) ~= "string" or typeof(radius) ~= "number" then
			continue
		end
		if (position - part.Position).Magnitude <= radius + SURFACE_MARGIN then
			return bodyId, part
		end
		local platform = viewpointOf(bodyId)
		if platform and (position - platform.Position).Magnitude <= VIEWPOINT_RANGE then
			return bodyId, part
		end
	end
	return nil, nil
end

local function checkPlaces()
	for player in states do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not root or not root:IsA("BasePart") then
			continue
		end
		local bodyId, part = bodyAt(root.Position)
		if not bodyId or not part then
			continue
		end
		if bodyId == "earth" then
			local biome = World.biomeAt(root.Position - part.Position)
			local name = BIOME_NAMES[biome]
			if name then
				visitPlace(player, "bioma:" .. biome, BIOME, name)
			end
		else
			local data = GameData.bodies[bodyId]
			if data then
				visitPlace(
					player,
					"corpo:" .. bodyId,
					BODY_PER_CHAPTER * math.max(data.chapter, 1),
					data.name
				)
			end
		end
	end
end

----------------------------------------------------------------------------
-- Events from other systems
----------------------------------------------------------------------------

local function onLearned(player: Player, scienceId: string)
	local state = states[player]
	local science = GameData.sciences[scienceId]
	if not state or not science then
		return
	end
	setStat(state, "Ciências", #KnowledgeSystem.getKnown(player))
	ScoreSystem.award(
		player,
		"ciencia:" .. scienceId,
		SCIENCE_BASE + SCIENCE_PER_TIER * science.tier,
		`Ciência: {science.name}`
	)
end

local function onCrafted(player: Player, itemId: string, _count: number)
	local item = GameData.items[itemId]
	if item then
		ScoreSystem.award(
			player,
			"item:" .. itemId,
			ITEM_BASE + ITEM_PER_TIER * item.tier,
			`Primeira vez: {item.name}`
		)
	end
end

local function onStepCompleted(player: Player, stepId: string)
	ScoreSystem.award(player, "missao:" .. stepId, QUEST_STEP, "Missão completa")
end

local function onEnemyDied(model: Model, enemyId: string, attackers: { Player })
	for _, player in attackers do
		if enemyId == "drone" then
			ScoreSystem.award(player, "drone", FIRST_DRONE, "Primeiro drone derrotado")
		elseif enemyId == "robo" then
			local bodyId = model:GetAttribute("BodyId")
			local name = model:GetAttribute("RobotName")
			if typeof(bodyId) ~= "string" then
				continue
			end
			local label = if typeof(name) == "string" then name else "Robô"
			if model:GetAttribute("Chief") == true then
				ScoreSystem.award(player, "chefe:" .. bodyId, FIRST_CHIEF, `Derrotou: {label}`)
			else
				ScoreSystem.award(player, "robo:" .. bodyId, FIRST_ROBOT, `Derrotou: {label}`)
			end
		end
	end
end

local function onColossalDefeated(helpers: { Player })
	for _, player in helpers do
		if
			not ScoreSystem.award(
				player,
				"colossal",
				COLOSSAL_FIRST,
				"Derrotou o Escavador Colossal!"
			)
		then
			ScoreSystem.add(player, COLOSSAL_AGAIN, "Ajudou a derrotar o Escavador de novo")
		end
	end
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

local function onPlayerAdded(player: Player)
	if states[player] or player.Parent == nil then
		return
	end
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats" -- the name Roblox's player list looks for
	-- The first stat is the one the player list sorts by.
	intValue("Pontos", stats)
	intValue("Ciências", stats)
	intValue("Lugares", stats)
	stats.Parent = player
	states[player] = {
		points = 0,
		places = 0,
		awarded = {},
		stats = stats,
	}
	player:SetAttribute("Score", 0)
end

----------------------------------------------------------------------------
-- Saving (SaveSystem)
----------------------------------------------------------------------------

local MAX_POINTS = 2 ^ 31 - 1 -- what an IntValue holds

export type SaveSnapshot = {
	points: number,
	places: number,
	awarded: { string },
}

function ScoreSystem.exportSave(player: Player): SaveSnapshot?
	local state = states[player]
	if not state then
		return nil
	end
	return {
		points = state.points,
		places = state.places,
		awarded = SaveData.list(state.awarded),
	}
end

-- Replaces the player's score with saved data (call after
-- KnowledgeSystem.importSave, so the Ciências column is right).
function ScoreSystem.importSave(player: Player, data: unknown)
	onPlayerAdded(player)
	local state = states[player]
	if not state then
		return
	end
	local saved: { [string]: any } = if typeof(data) == "table" then data :: any else {}
	state.points = SaveData.integer(saved.points, 0, MAX_POINTS, 0)
	state.places = SaveData.integer(saved.places, 0, 10000, 0)
	state.awarded = SaveData.set(saved.awarded)
	setStat(state, "Pontos", state.points)
	setStat(state, "Lugares", state.places)
	setStat(state, "Ciências", #KnowledgeSystem.getKnown(player))
	player:SetAttribute("Score", state.points)
	ScoreSystem.changed:Fire(player, state.points)
end

function ScoreSystem.init()
	DevSystem.register(
		"pontos",
		"mostra seus pontos e o placar do servidor",
		function(player: Player, _args: { string }): string?
			local list = {}
			for other, state in states do
				table.insert(list, { name = other.DisplayName, points = state.points })
			end
			table.sort(list, function(a, b)
				return a.points > b.points
			end)
			local lines = { `Você tem {ScoreSystem.get(player)} ⭐` }
			for index, entry in list do
				table.insert(lines, `{index}. {entry.name}: {entry.points}`)
			end
			return table.concat(lines, "\n")
		end
	)
end

function ScoreSystem.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		-- Deferred, so SaveSystem can still read the score on its way out.
		local state = states[player]
		task.defer(function()
			if states[player] == state then
				states[player] = nil
			end
		end)
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	KnowledgeSystem.learned:Connect(onLearned)
	CraftingSystem.crafted:Connect(onCrafted)
	QuestSystem.stepCompleted:Connect(onStepCompleted)
	EnemySystem.died:Connect(onEnemyDied)
	StorySystem.defeated:Connect(onColossalDefeated)

	World.waitUntilReady()
	while true do
		task.wait(PLACE_CHECK)
		checkPlaces()
	end
end

return ScoreSystem
