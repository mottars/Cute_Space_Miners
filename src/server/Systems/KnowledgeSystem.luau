--!strict
-- The sciences each player knows, and the four ways to learn one
-- (Data/sciences.json, learn.type):
--   book      read the book at the school, library or university (a
--             ProximityPrompt "Ler" on every instance tagged Book)
--   discover  collect a resource for the first time (Helium-3 teaches
--             nuclear fusion). Found too early? It is remembered and
--             learned as soon as its requirements are known.
--   research  pay the cost at a laboratory (from the Ciências journal)
--   feat      do something a number of times (KnowledgeSystem.addFeat)
-- A science is only learned when every science in `requires` is known.
--
-- Saved with the rest of the progress (SaveSystem, through exportSave and
-- importSave).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Tags = require(Shared:WaitForChild("Tags"))

local DevSystem = require(script.Parent.DevSystem)
local InventorySystem = require(script.Parent.InventorySystem)
local NotifySystem = require(script.Parent.NotifySystem)
local World = require(script.Parent.World)

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local PlayerCheck = require(Gameplay:WaitForChild("PlayerCheck"))
local SaveData = require(Gameplay:WaitForChild("SaveData"))
local Prompts = require(Gameplay:WaitForChild("Prompts"))
local Stations = require(Gameplay:WaitForChild("Stations"))

local BOOK_DISTANCE = 10 -- prompt distance
local DISTANCE_SLACK = 4 -- extra studs the server allows for lag
local MAX_FEAT = 1000000

local VALID_HOW: { [string]: boolean } = {
	book = true,
	discover = true,
	research = true,
	feat = true,
}

-- How feat progress is shown to the player.
local FEAT_NAMES: { [string]: string } = {
	curar_animais = "Animais cuidados",
}

export type Snapshot = {
	known: { string },
	feats: { [string]: number },
	pending: { string }, -- discoveries waiting for their requirements
}

type State = {
	known: { [string]: boolean },
	feats: { [string]: number },
	seen: { [string]: boolean }, -- resources collected at least once
	pending: { [string]: boolean },
	syncQueued: boolean,
}

local KnowledgeSystem = {}

-- (player, scienceId) every time a player learns a science.
KnowledgeSystem.learned = Signal.new() :: Signal.Signal<Player, string>

local states: { [Player]: State } = {}
local syncRemote: RemoteEvent? = nil
local bookRemote: RemoteEvent? = nil
local learnedRemote: RemoteEvent? = nil

----------------------------------------------------------------------------
-- State and sync
----------------------------------------------------------------------------

local function keys(map: { [string]: boolean }): { string }
	local list = {}
	for id in map do
		table.insert(list, id)
	end
	return list
end

local function sendSync(player: Player)
	local state = states[player]
	local remote = syncRemote
	if not state or not remote then
		return
	end
	state.syncQueued = false
	local payload: Snapshot = {
		known = keys(state.known),
		feats = table.clone(state.feats),
		pending = keys(state.pending),
	}
	remote:FireClient(player, payload)
end

local function queueSync(player: Player, state: State)
	if state.syncQueued then
		return
	end
	state.syncQueued = true
	task.defer(sendSync, player)
end

local function requiresMet(state: State, science: GameData.Science): boolean
	for _, required in science.requires do
		if not state.known[required] then
			return false
		end
	end
	return true
end

-- "Combustão e Geologia básica"
local function missingNames(state: State, science: GameData.Science): string
	local names = {}
	for _, required in science.requires do
		if not state.known[required] then
			table.insert(names, GameData.displayName(required))
		end
	end
	if #names <= 1 then
		return names[1] or ""
	end
	local last = table.remove(names) :: string
	return `{table.concat(names, ", ")} e {last}`
end

-- "2 Chip, 4 Folha de grafeno"
local function missingCost(player: Player, cost: { [string]: number }): string
	local parts = {}
	for id, need in cost do
		local missing = need - InventorySystem.count(player, id)
		if missing > 0 then
			table.insert(parts, `{missing} {GameData.displayName(id)}`)
		end
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

-- Marks a science as known and celebrates. Does not check requirements.
local function learnNow(player: Player, state: State, science: GameData.Science, how: string)
	state.known[science.id] = true
	state.pending[science.id] = nil
	queueSync(player, state)
	NotifySystem.send(player, `Nova ciência: {science.name}! ✨`, "science")
	local remote = learnedRemote
	if remote then
		remote:FireClient(player, science.id, how)
	end
	KnowledgeSystem.learned:Fire(player, science.id)
end

-- Learns what was waiting for its requirements: discoveries made too early
-- and feats already done. Repeats while something new was learned.
local function checkWaiting(player: Player, state: State)
	local progressed = true
	while progressed do
		progressed = false
		for scienceId in table.clone(state.pending) do
			local science = GameData.sciences[scienceId]
			if not science or state.known[scienceId] then
				state.pending[scienceId] = nil
			elseif requiresMet(state, science) then
				learnNow(player, state, science, "discover")
				progressed = true
			end
		end
		for _, science in GameData.scienceList do
			local learn = science.learn
			local feat = learn.feat
			if
				feat
				and learn.type == "feat"
				and not state.known[science.id]
				and (state.feats[feat] or 0) >= (learn.count or 1)
				and requiresMet(state, science)
			then
				learnNow(player, state, science, "feat")
				progressed = true
			end
		end
	end
end

----------------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------------

function KnowledgeSystem.knows(player: Player, scienceId: string): boolean
	local state = states[player]
	return state ~= nil and state.known[scienceId] == true
end

-- Learns a science when all its requirements are known. `how` is "book",
-- "discover", "research" or "feat". False if it is unknown, already known
-- or its requirements are missing.
function KnowledgeSystem.learn(player: Player, scienceId: string, how: string): boolean
	local state = states[player]
	if not state or typeof(scienceId) ~= "string" or not VALID_HOW[how] then
		return false
	end
	local science = GameData.sciences[scienceId]
	if not science or state.known[scienceId] or not requiresMet(state, science) then
		return false
	end
	learnNow(player, state, science, how)
	checkWaiting(player, state)
	return true
end

-- Counts something the player did ("curar_animais"); a science learned by
-- that feat is learned when the count is reached.
function KnowledgeSystem.addFeat(player: Player, featId: string, amount: number?)
	local state = states[player]
	if not state or typeof(featId) ~= "string" then
		return
	end
	local add = math.floor(if amount == nil then 1 else amount)
	if not PlayerCheck.isFinite(add) or add < 1 then
		return
	end
	local total = math.min((state.feats[featId] or 0) + add, MAX_FEAT)
	state.feats[featId] = total
	queueSync(player, state)
	checkWaiting(player, state)

	-- Show the progress toward sciences still waiting for this feat.
	for _, science in GameData.scienceList do
		local learn = science.learn
		if learn.type == "feat" and learn.feat == featId and not state.known[science.id] then
			local label = FEAT_NAMES[featId] or featId
			NotifySystem.send(
				player,
				`{label}: {math.min(total, learn.count or 1)}/{learn.count or 1}`,
				"good"
			)
		end
	end
end

function KnowledgeSystem.getFeat(player: Player, featId: string): number
	local state = states[player]
	return if state then state.feats[featId] or 0 else 0
end

-- All the science ids the player knows.
function KnowledgeSystem.getKnown(player: Player): { string }
	local state = states[player]
	return if state then keys(state.known) else {}
end

----------------------------------------------------------------------------
-- Discoveries: the first time a resource lands in the backpack
----------------------------------------------------------------------------

local function onInventoryChanged(player: Player, id: string, newCount: number)
	if newCount <= 0 then
		return
	end
	local state = states[player]
	if not state or state.seen[id] then
		return
	end
	state.seen[id] = true
	local science = GameData.discoveryOf(id)
	if not science or state.known[science.id] then
		return
	end
	if requiresMet(state, science) then
		learnNow(player, state, science, "discover")
		checkWaiting(player, state)
	elseif not state.pending[science.id] then
		state.pending[science.id] = true
		queueSync(player, state)
		NotifySystem.send(
			player,
			`Que descoberta! Para entender {GameData.displayName(id)}, aprenda antes: {missingNames(
				state,
				science
			)}.`,
			"info"
		)
	end
end

----------------------------------------------------------------------------
-- Books
----------------------------------------------------------------------------

local canRead = Net.rateLimiter(3)

local function onRead(player: Player, book: Instance, host: BasePart)
	local state = states[player]
	if not state or not canRead(player) then
		return
	end
	local root = PlayerCheck.getRoot(player)
	if not root or PlayerCheck.distanceTo(root.Position, host) > BOOK_DISTANCE + DISTANCE_SLACK then
		return
	end
	local scienceId = book:GetAttribute("ScienceId")
	local science = if typeof(scienceId) == "string" then GameData.sciences[scienceId] else nil
	if not science then
		return
	end
	local remote = bookRemote
	if state.known[science.id] then
		-- Reading again is fine: show the page once more.
		if remote then
			remote:FireClient(player, science.id, false)
		end
		return
	end
	if not requiresMet(state, science) then
		NotifySystem.send(
			player,
			`Este livro ainda é difícil: aprenda antes {missingNames(state, science)}.`,
			"warning"
		)
		return
	end
	if remote then
		remote:FireClient(player, science.id, true)
	end
	learnNow(player, state, science, "book")
	checkWaiting(player, state)
end

local function bookTitle(book: Instance): string
	local scienceId = book:GetAttribute("ScienceId")
	local science = if typeof(scienceId) == "string" then GameData.sciences[scienceId] else nil
	if not science then
		return "Livro"
	end
	return science.learn.book or science.name
end

local function setupBook(book: Instance): (() -> ())?
	local host = Prompts.hostPart(book)
	if not host then
		return nil
	end
	local prompt = Prompts.create(host, {
		actionText = "Ler",
		objectText = bookTitle(book),
		distance = BOOK_DISTANCE,
		name = "ReadPrompt",
		lineOfSight = true,
	})
	local triggered = prompt.Triggered:Connect(function(player)
		onRead(player, book, host)
	end)
	-- The world may set or change the science after tagging the book.
	local attribute = book:GetAttributeChangedSignal("ScienceId"):Connect(function()
		prompt.ObjectText = bookTitle(book)
	end)
	return function()
		triggered:Disconnect()
		attribute:Disconnect()
		prompt:Destroy()
	end
end

----------------------------------------------------------------------------
-- Research at a laboratory
----------------------------------------------------------------------------

local canResearch = Net.rateLimiter(2)

local function onResearch(player: Player, scienceId: unknown)
	local state = states[player]
	if not state or not canResearch(player) or not PlayerCheck.isId(scienceId) then
		return
	end
	local science = GameData.sciences[scienceId :: string]
	if not science or science.learn.type ~= "research" or state.known[science.id] then
		return
	end
	local root = PlayerCheck.getRoot(player)
	if not root then
		return
	end
	if not requiresMet(state, science) then
		NotifySystem.send(player, `Aprenda antes: {missingNames(state, science)}.`, "warning")
		return
	end
	if not Stations.findNear("laboratorio", root.Position, Stations.RANGE + DISTANCE_SLACK) then
		NotifySystem.send(player, "Chegue perto de um Laboratório para pesquisar. 🔬", "warning")
		return
	end
	local cost = science.learn.cost or {}
	if not InventorySystem.removeMany(player, cost) then
		NotifySystem.send(player, `Faltam materiais: {missingCost(player, cost)}.`, "warning")
		return
	end
	learnNow(player, state, science, "research")
	checkWaiting(player, state)
end

----------------------------------------------------------------------------
-- Players
----------------------------------------------------------------------------

local function onPlayerAdded(player: Player)
	if states[player] or player.Parent == nil then
		return
	end
	local state: State = {
		known = {},
		feats = {},
		seen = {},
		pending = {},
		syncQueued = false,
	}
	states[player] = state
	queueSync(player, state)
end

local function onPlayerRemoving(player: Player)
	-- Deferred, so SaveSystem can still read the sciences on its way out.
	local state = states[player]
	task.defer(function()
		if states[player] == state then
			states[player] = nil
		end
	end)
end

----------------------------------------------------------------------------
-- Saving (SaveSystem)
----------------------------------------------------------------------------

export type SaveSnapshot = {
	known: { string },
	feats: { [string]: number },
	seen: { string },
	pending: { string },
}

function KnowledgeSystem.exportSave(player: Player): SaveSnapshot?
	local state = states[player]
	if not state then
		return nil
	end
	return {
		known = SaveData.list(state.known),
		feats = table.clone(state.feats),
		seen = SaveData.list(state.seen),
		pending = SaveData.list(state.pending),
	}
end

local function isScience(id: string): boolean
	return GameData.sciences[id] ~= nil
end

-- Replaces what the player knows with saved data, quietly (no `learned`
-- signals: these are not new). Unknown ids are dropped.
function KnowledgeSystem.importSave(player: Player, data: unknown)
	onPlayerAdded(player)
	local state = states[player]
	if not state then
		return
	end
	local saved: { [string]: any } = if typeof(data) == "table" then data :: any else {}
	state.known = SaveData.set(saved.known, isScience)
	state.feats = SaveData.counts(saved.feats, MAX_FEAT)
	state.seen = SaveData.set(saved.seen, GameData.isThing)
	state.pending = SaveData.set(saved.pending, isScience)
	for id in state.known do
		state.pending[id] = nil
	end
	queueSync(player, state)
end

local canRequestSync = Net.rateLimiter(1)

----------------------------------------------------------------------------
-- Test commands (Studio only)
----------------------------------------------------------------------------

-- Learns a science and everything it needs, without the celebrations.
local function learnWithRequirements(player: Player, state: State, science: GameData.Science)
	for _, required in science.requires do
		local requiredScience = GameData.sciences[required]
		if requiredScience and not state.known[required] then
			learnWithRequirements(player, state, requiredScience)
		end
	end
	if not state.known[science.id] then
		state.known[science.id] = true
		state.pending[science.id] = nil
		KnowledgeSystem.learned:Fire(player, science.id)
	end
end

local function registerCommands()
	DevSystem.register(
		"aprender",
		"aprende uma ciência (e o que ela precisa): /aprender ceramica ou /aprender tudo",
		function(player, args)
			local state = states[player]
			local id = args[1]
			if not state or not id then
				return "Use: /aprender <id> ou /aprender tudo"
			end
			if id == "tudo" then
				for _, science in GameData.scienceList do
					learnWithRequirements(player, state, science)
				end
				queueSync(player, state)
				return `Você aprendeu todas as {#GameData.scienceList} ciências!`
			end
			local science = GameData.sciences[id]
			if not science then
				local similar = {}
				for _, entry in GameData.scienceList do
					if string.find(entry.id, id, 1, true) and #similar < 6 then
						table.insert(similar, entry.id)
					end
				end
				if #similar > 0 then
					return `Não conheço a ciência "{id}". Você quis dizer: {table.concat(
						similar,
						", "
					)}?`
				end
				return `Não conheço a ciência "{id}".`
			end
			if state.known[id] then
				return `Você já sabe {science.name}.`
			end
			for _, required in science.requires do
				local requiredScience = GameData.sciences[required]
				if requiredScience then
					learnWithRequirements(player, state, requiredScience)
				end
			end
			queueSync(player, state)
			KnowledgeSystem.learn(player, id, "research")
			return nil
		end
	)

	DevSystem.register("esquecer", "esquece todas as ciências e conquistas", function(player)
		local state = states[player]
		if not state then
			return nil
		end
		table.clear(state.known)
		table.clear(state.feats)
		table.clear(state.seen)
		table.clear(state.pending)
		queueSync(player, state)
		return "Você esqueceu todas as ciências."
	end)
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function KnowledgeSystem.init()
	syncRemote = Net.event("Knowledge.Sync")
	bookRemote = Net.event("Knowledge.Book")
	learnedRemote = Net.event("Knowledge.Learned")
	Net.event("Knowledge.Research").OnServerEvent:Connect(onResearch)
	Net.event("Knowledge.RequestSync").OnServerEvent:Connect(function(player)
		if canRequestSync(player) then
			sendSync(player)
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	registerCommands()
end

function KnowledgeSystem.start()
	InventorySystem.changed:Connect(onInventoryChanged)
	World.waitUntilReady()
	Prompts.watchTag(Tags.Book, setupBook)
end

return KnowledgeSystem
