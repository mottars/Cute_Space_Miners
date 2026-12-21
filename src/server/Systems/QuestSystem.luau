--!strict
-- The story quests, per player (see Story/Quests for the steps).
--
-- Each player is on one step at a time. Talking steps are completed by the
-- NPC dialogs (Story/Dialogs, through QuestSystem.context); the rest are
-- checked here, from other systems' signals and a slow check loop: items in
-- the inventory, sciences known, being near the robot, drones defeated,
-- animals healed and the story stage.
--
-- The Escavador Colossal counts per player: only who helped defeat it (broke
-- a core or was near; StorySystem.defeated) gets the credit. A player who
-- gets there later waits for it to come back (StorySystem brings it back
-- while someone is on one of those steps).
--
-- The client's tracker reads the player's attributes:
--   QuestIndex, QuestTotal, QuestStep, QuestTitle, QuestHint,
--   QuestCurrent, QuestGoal, QuestDoneAt (server time), QuestDoneTitle
--
-- API: QuestSystem.context(player) -> Types.DialogContext,
--      QuestSystem.currentStep(player) -> string?,
--      QuestSystem.complete(player, stepId) -> boolean,
--      QuestSystem.setStep(player, index),
--      QuestSystem.stepCompleted (Signal<Player, string>),
--      QuestSystem.exportSave(player) / importSave(player, data) (SaveSystem)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local StoryLib = script.Parent.Parent:WaitForChild("Story")
local Nature = require(StoryLib:WaitForChild("Nature"))
local Optional = require(StoryLib:WaitForChild("Optional"))
local Quests = require(StoryLib:WaitForChild("Quests"))
local Types = require(StoryLib:WaitForChild("Types"))

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local SaveData = require(Gameplay:WaitForChild("SaveData"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local EnemySystem = require(script.Parent:WaitForChild("EnemySystem"))
local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))
local StorySystem = require(script.Parent:WaitForChild("StorySystem"))

local CHECK_INTERVAL = 0.5 -- seconds between automatic step checks
local HEAL_CREDIT_RADIUS = 25 -- players this close to a healed animal get the credit

type State = {
	index: number,
	progress: number,
	heals: number,
	drones: number,
	given: { [string]: boolean },
	taught: { [string]: boolean }, -- sciences taught by NPCs without a KnowledgeSystem
	beatColossal: boolean, -- helped defeat the Escavador Colossal
}

local QuestSystem = {}

-- Fires (player, stepId) when a player completes a step.
QuestSystem.stepCompleted = Signal.new() :: Signal.Signal<Player, string>

local states: { [Player]: State } = {}

local function stepAt(index: number): Quests.Step?
	return Quests.steps[index]
end

local function knows(player: Player, state: State, scienceId: string): boolean
	return state.taught[scienceId] == true or Optional.knows(player, scienceId)
end

local function knownCount(player: Player, state: State, list: { string }): number
	local count = 0
	for _, scienceId in list do
		if knows(player, state, scienceId) then
			count += 1
		end
	end
	return count
end

local function hintFor(step: Quests.Step, state: State?): string
	local stage = StorySystem.stageIndex()
	if step.waitHint and stage < 2 then
		return step.waitHint
	end
	-- The robot is down (someone else beat it): it comes back for you.
	if step.returnHint and stage >= 4 and not (state and state.beatColossal) then
		return step.returnHint
	end
	return step.hint
end

local function publish(player: Player, state: State)
	local step = stepAt(state.index)
	if not step then
		return
	end
	player:SetAttribute("QuestIndex", state.index)
	player:SetAttribute("QuestTotal", #Quests.steps)
	player:SetAttribute("QuestStep", step.id)
	player:SetAttribute("QuestTitle", step.title)
	player:SetAttribute("QuestHint", hintFor(step, state))
	player:SetAttribute("QuestCurrent", math.min(state.progress, step.goal))
	player:SetAttribute("QuestGoal", step.goal)
end

local function setProgress(player: Player, state: State, progress: number)
	if state.progress ~= progress then
		state.progress = progress
		publish(player, state)
	end
end

local function advance(player: Player, state: State)
	local step = stepAt(state.index)
	if not step or state.index >= #Quests.steps then
		return
	end
	state.index += 1
	state.progress = 0
	player:SetAttribute("QuestDoneTitle", step.title)
	player:SetAttribute("QuestDoneAt", Workspace:GetServerTimeNow())
	publish(player, state)
	NotifySystem.send(player, `Missão completa: {step.title}!`, "good")
	QuestSystem.stepCompleted:Fire(player, step.id)
end

-- Checks the current step of one player and completes it when it is done.
local function check(player: Player)
	local state = states[player]
	local step = if state then stepAt(state.index) else nil
	if not state or not step then
		return
	end
	local id = step.id
	local stage = StorySystem.stageIndex()
	local done = false

	if id == "ler_livros" then
		local count = knownCount(player, state, Quests.BOOKS)
		setProgress(player, state, count)
		done = count >= #Quests.BOOKS
	elseif id == "ver_vale" then
		local site = StorySystem.getSite()
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if stage >= 2 and site and root and root:IsA("BasePart") then
			done = (root.Position - site).Magnitude <= Quests.VALLEY_DISTANCE
		end
		-- The hint changes when the sky opens.
		if player:GetAttribute("QuestHint") ~= hintFor(step, state) then
			publish(player, state)
		end
	elseif id == "juntar_materiais" then
		local total = 0
		local ready = true
		for _, material in Quests.MATERIALS do
			local count = Optional.count(player, material.id)
			total += math.min(count, material.amount)
			if count < material.amount then
				ready = false
			end
		end
		setProgress(player, state, total)
		done = ready or Optional.count(player, "picareta_pedra") > 0
	elseif id == "fazer_picareta" then
		done = Optional.count(player, "picareta_pedra") > 0
	elseif id == "curar_animais" then
		setProgress(player, state, state.heals)
		done = state.heals >= Quests.HEALS or knows(player, state, "biologia")
	elseif id == "derrotar_drones" then
		setProgress(player, state, state.drones)
		done = state.drones >= Quests.DRONES or state.beatColossal
	elseif id == "derrotar_colossal" then
		done = state.beatColossal
	elseif id == "estudar" then
		local count = knownCount(player, state, Quests.STUDY)
		setProgress(player, state, count)
		done = count >= #Quests.STUDY
	end

	if done then
		advance(player, state)
	elseif step.returnHint and player:GetAttribute("QuestHint") ~= hintFor(step, state) then
		publish(player, state)
	end
end

----------------------------------------------------------------------------
-- API
----------------------------------------------------------------------------

function QuestSystem.currentStep(player: Player): string?
	local state = states[player]
	local step = if state then stepAt(state.index) else nil
	return if step then step.id else nil
end

-- Completes `stepId` when it is the player's current step.
function QuestSystem.complete(player: Player, stepId: string): boolean
	local state = states[player]
	local step = if state then stepAt(state.index) else nil
	if not state or not step or step.id ~= stepId or state.index >= #Quests.steps then
		return false
	end
	advance(player, state)
	return true
end

-- Jumps a player to a step (1 = the first one). For tests.
function QuestSystem.setStep(player: Player, index: number)
	local state = states[player]
	if not state then
		return
	end
	state.index = math.clamp(math.floor(index), 1, #Quests.steps)
	state.progress = 0
	state.heals = 0
	state.drones = 0
	state.beatColossal = state.index > (Quests.indexOf.derrotar_colossal or math.huge)
	publish(player, state)
end

-- What the dialogs know about a player (functions stay live after a step
-- changes; the plain fields are a snapshot).
function QuestSystem.context(player: Player): Types.DialogContext
	local state = states[player]
	local step = if state then stepAt(state.index) else nil
	local function reached(stepId: string): boolean
		local current = states[player]
		local index = Quests.indexOf[stepId]
		return current ~= nil and index ~= nil and current.index >= index
	end
	return {
		player = player,
		stage = StorySystem.getStage(),
		step = if step then step.id else "",
		progress = if state then state.progress else 0,
		goal = if step then step.goal else 1,
		hint = if step then hintFor(step, state) else "",
		canTeachAll = Optional.get("KnowledgeSystem") == nil,
		count = function(itemId: string): number
			return Optional.count(player, itemId)
		end,
		knows = function(scienceId: string): boolean
			local current = states[player]
			return current ~= nil and knows(player, current, scienceId)
		end,
		learn = function(scienceId: string): boolean
			local current = states[player]
			if not current then
				return false
			end
			if Optional.get("KnowledgeSystem") == nil then
				current.taught[scienceId] = true
			else
				Optional.call("KnowledgeSystem", "learn", player, scienceId, "book")
			end
			task.defer(check, player)
			return knows(player, current, scienceId)
		end,
		complete = function(stepId: string): boolean
			return QuestSystem.complete(player, stepId)
		end,
		giveOnce = function(key: string, itemId: string, amount: number): boolean
			local current = states[player]
			if not current or current.given[key] then
				return false
			end
			if Optional.add(player, itemId, amount) then
				current.given[key] = true
				return true
			end
			return false
		end,
		reached = reached,
		status = function(): (string, string)
			local current = states[player]
			local now = if current then stepAt(current.index) else nil
			if not now then
				return "Explorar", ""
			end
			return now.title, hintFor(now, current)
		end,
	}
end

----------------------------------------------------------------------------
-- Events from other systems
----------------------------------------------------------------------------

local function onDroneDied(_model: Model, enemyId: string, attackers: { Player })
	if enemyId ~= "drone" then
		return
	end
	for _, player in attackers do
		local state = states[player]
		local step = if state then stepAt(state.index) else nil
		if state and step and step.id == "derrotar_drones" then
			state.drones += 1
			check(player)
		end
	end
end

local function onAnimalHealed(_animal: Instance, position: Vector3)
	for player, state in states do
		local step = stepAt(state.index)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if
			step
			and step.id == "curar_animais"
			and root
			and root:IsA("BasePart")
			and (root.Position - position).Magnitude <= HEAL_CREDIT_RADIUS
		then
			state.heals += 1
			check(player)
		end
	end
end

local function onPlayerAdded(player: Player)
	if states[player] or player.Parent == nil then
		return
	end
	local state: State = {
		index = 1,
		progress = 0,
		heals = 0,
		drones = 0,
		given = {},
		taught = {},
		beatColossal = false,
	}
	states[player] = state
	publish(player, state)
end

----------------------------------------------------------------------------
-- Saving (SaveSystem)
----------------------------------------------------------------------------

export type SaveSnapshot = {
	step: string, -- the step id, so reordering the steps keeps the place
	index: number,
	progress: number,
	heals: number,
	drones: number,
	given: { string },
	taught: { string },
	beatColossal: boolean,
}

function QuestSystem.exportSave(player: Player): SaveSnapshot?
	local state = states[player]
	if not state then
		return nil
	end
	local step = stepAt(state.index)
	return {
		step = if step then step.id else "",
		index = state.index,
		progress = state.progress,
		heals = state.heals,
		drones = state.drones,
		given = SaveData.list(state.given),
		taught = SaveData.list(state.taught),
		beatColossal = state.beatColossal,
	}
end

function QuestSystem.importSave(player: Player, data: unknown)
	onPlayerAdded(player)
	local state = states[player]
	if not state then
		return
	end
	local saved: { [string]: any } = if typeof(data) == "table" then data :: any else {}
	local total = #Quests.steps
	local index = if typeof(saved.step) == "string" then Quests.indexOf[saved.step] else nil
	state.index = index or SaveData.integer(saved.index, 1, total, 1)
	state.progress = SaveData.integer(saved.progress, 0, 1000000, 0)
	state.heals = SaveData.integer(saved.heals, 0, 1000000, 0)
	state.drones = SaveData.integer(saved.drones, 0, 1000000, 0)
	state.given = SaveData.set(saved.given)
	state.taught = SaveData.set(saved.taught)
	state.beatColossal = saved.beatColossal == true
		or state.index > (Quests.indexOf.derrotar_colossal or math.huge)
	publish(player, state)
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function QuestSystem.init()
	DevSystem.register(
		"missao",
		"pula para uma missão: /missao 1 a /missao 14",
		function(player: Player, args: { string }): string?
			local index = tonumber(args[1] or "")
			if not index then
				local current = states[player]
				return `Você está na missão {if current then current.index else 0} de {#Quests.steps}. Use: /missao <número>`
			end
			QuestSystem.setStep(player, index)
			local step = stepAt(math.clamp(math.floor(index), 1, #Quests.steps))
			return if step then `Missão: {step.title}` else nil
		end
	)
end

function QuestSystem.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		-- Deferred, so SaveSystem can still read the quest on its way out.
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

	EnemySystem.died:Connect(onDroneDied)
	StorySystem.defeated:Connect(function(helpers: { Player })
		for _, player in helpers do
			local state = states[player]
			if state then
				state.beatColossal = true
				check(player)
			end
		end
	end)
	Nature.healed:Connect(onAnimalHealed)
	StorySystem.stageChanged:Connect(function()
		for player in states do
			check(player)
		end
	end)

	-- Instant checks when other teams' systems tell us something changed.
	local function checkPlayer(player: any)
		if typeof(player) == "Instance" and player:IsA("Player") and states[player] then
			check(player)
		end
	end
	Optional.connect("InventorySystem", "changed", checkPlayer)
	Optional.connect("KnowledgeSystem", "learned", checkPlayer)
	Optional.connect("CraftingSystem", "crafted", checkPlayer)

	local timer = 0
	RunService.Heartbeat:Connect(function(dt: number)
		timer += dt
		if timer < CHECK_INTERVAL then
			return
		end
		timer = 0
		for player in states do
			check(player)
		end
	end)
end

return QuestSystem
