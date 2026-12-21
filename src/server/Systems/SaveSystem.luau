--!strict
-- Saves each player's progress in a DataStore, so it is still there the
-- next time they play: points (ScoreSystem), backpack and hotbar
-- (InventorySystem), sciences and feats (KnowledgeSystem), the quest step
-- (QuestSystem) and the workstations in the house (CraftingSystem). The
-- shared story of the server (the Escavador, the pollution) is not saved.
--
-- One key per player ("player_<UserId>"), always written with UpdateAsync.
-- The saved table:
--   version   schema version (MIGRATIONS bring old saves up to date)
--   lock      { session, time } while a server is using the save
--   savedAt   os.time() of the last write
--   score, inventory, knowledge, quest, stations   each system's snapshot
--
-- Session lock: a server claims the save when the player joins and frees it
-- when they leave. If another server still holds it (the player just
-- hopped servers and the old one is still writing), we wait up to
-- LOCK_WAIT for it; after that, or when the lock is old (a server that
-- crashed), we take it over. A server whose lock was taken stops writing that save and sends
-- its copy of the player away, so two servers never overwrite each other.
--
-- When it saves: every AUTOSAVE seconds, when the player leaves, and for
-- everyone when the server shuts down (BindToClose).
--
-- Loading holds the character back (World spawns a player only once the
-- "ProgressLoaded" attribute is true), so nothing done before the save
-- arrives is lost. If the save cannot be read on a live server, the player
-- is asked to rejoin instead of playing on an empty profile (whose next
-- save would wipe the real one).
--
-- Studio: uses a separate store (STUDIO_STORE), so tests never touch the
-- real saves. It only works with "Enable Studio Access to API Services"
-- on in Game Settings > Security (and the place published); without it
-- the game runs normally and says the progress is not being saved.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CraftingSystem = require(script.Parent:WaitForChild("CraftingSystem"))
local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local InventorySystem = require(script.Parent:WaitForChild("InventorySystem"))
local KnowledgeSystem = require(script.Parent:WaitForChild("KnowledgeSystem"))
local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))
local QuestSystem = require(script.Parent:WaitForChild("QuestSystem"))
local ScoreSystem = require(script.Parent:WaitForChild("ScoreSystem"))
local World = require(script.Parent:WaitForChild("World"))

-- Tuning
local LIVE_STORE = "Progresso_v1"
local STUDIO_STORE = "Progresso_Studio_v1"
local CURRENT_VERSION = 1
local AUTOSAVE = 60 -- seconds between saves of one player
local AUTOSAVE_CHECK = 5 -- seconds between looks at who is due
local LOCK_STALE = 5 * 60 -- seconds: an older lock belongs to a dead server
local LOCK_WAIT = 40 -- seconds to wait for another server to free the save
local LOCK_RETRY = 3 -- seconds between tries while waiting
local ATTEMPTS = 5 -- tries of one DataStore call
local SHUTDOWN_WAIT = 25 -- seconds BindToClose waits for the last saves
local STUDIO_SHUTDOWN_WAIT = 8

local IS_STUDIO = RunService:IsStudio()
-- game.JobId is "" in Studio, so every Studio run gets its own id.
local SERVER_ID = if game.JobId ~= ""
	then game.JobId
	else "studio-" .. HttpService:GenerateGUID(false)

local MIGRATIONS: { [number]: (any) -> any } = {
	-- [1] = function(data) ... return data end, -- from version 1 to 2
}

local SECTIONS = { "score", "inventory", "knowledge", "quest", "stations" }

type Session = {
	player: Player,
	userId: number,
	key: string,
	-- The lock owner: this server and this visit, so rejoining the same
	-- server is a new session too.
	id: string,
	loaded: boolean, -- the save was read and given to the systems
	stolen: boolean, -- another server took the save over: stop writing
	saving: boolean,
	lastSave: number, -- os.clock()
	lastSnapshot: { [string]: any },
}

local SaveSystem = {}

local store: DataStore? = nil
-- Why saving is off (Studio without API access), or nil when it works.
local disabledReason: string? = nil
local sessions: { [Player]: Session } = {}
-- Sessions still writing their last save or still loading, by user id
-- (a player who rejoins this server waits for them).
local busy: { [number]: Session } = {}
local closing = false

----------------------------------------------------------------------------
-- DataStore calls
----------------------------------------------------------------------------

local function getStore(): DataStore?
	if store or disabledReason then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(if IS_STUDIO then STUDIO_STORE else LIVE_STORE)
	end)
	if ok then
		store = result
	else
		warn(`[SaveSystem] GetDataStore failed: {result}`)
	end
	return store
end

local function withRetry(what: string, fn: () -> ()): boolean
	local delaySeconds = 1
	for attempt = 1, ATTEMPTS do
		local ok, err = pcall(fn)
		if ok then
			return true
		end
		warn(`[SaveSystem] {what} failed ({attempt}/{ATTEMPTS}): {err}`)
		if attempt < ATTEMPTS then
			-- While the server shuts down there is no time to wait long.
			task.wait(if closing then 0.5 else delaySeconds)
			delaySeconds = math.min(delaySeconds * 2, 8)
		end
	end
	return false
end

local function migrate(data: { [string]: any }): { [string]: any }?
	local version = if typeof(data.version) == "number" then data.version else 1
	while version < CURRENT_VERSION do
		local step = MIGRATIONS[version]
		if not step then
			warn(`[SaveSystem] no migration from version {version}`)
			return nil
		end
		data = step(data)
		version += 1
	end
	data.version = version
	return data
end

local function newProfile(): { [string]: any }
	return { version = CURRENT_VERSION }
end

-- A lock that nobody uses any more: old, or (in Studio) left by an earlier
-- test run that was stopped before it could save.
local function isStale(lock: any): boolean
	if typeof(lock) ~= "table" or typeof(lock.time) ~= "number" then
		return true
	end
	if
		IS_STUDIO
		and typeof(lock.session) == "string"
		and string.sub(lock.session, 1, 7) == "studio-"
	then
		return true
	end
	return os.time() - lock.time >= LOCK_STALE
end

local function ownsLock(old: any, session: Session): boolean
	return typeof(old) == "table" and typeof(old.lock) == "table" and old.lock.session == session.id
end

-- Frees the lock without changing the data (a player who left before
-- playing).
local function release(session: Session)
	local activeStore = getStore()
	if not activeStore then
		return
	end
	withRetry(`release {session.key}`, function()
		activeStore:UpdateAsync(session.key, function(old: any)
			if not ownsLock(old, session) then
				return nil
			end
			old.lock = nil
			return old, { session.userId }
		end)
	end)
end

----------------------------------------------------------------------------
-- Snapshot <-> systems
----------------------------------------------------------------------------

-- Each system's part of the save. A part a system cannot give (it has
-- already dropped the player, or it failed) keeps its last known value.
local function snapshotOf(session: Session): { [string]: any }
	local player = session.player
	local exporters: { [string]: (Player) -> any } = {
		score = ScoreSystem.exportSave,
		inventory = InventorySystem.exportSave,
		knowledge = KnowledgeSystem.exportSave,
		quest = QuestSystem.exportSave,
		stations = CraftingSystem.exportSave,
	}
	local snapshot = table.clone(session.lastSnapshot)
	for name, exporter in exporters do
		local ok, value = pcall(exporter, player)
		if ok and value ~= nil then
			snapshot[name] = value
		elseif not ok then
			warn(`[SaveSystem] {name}.exportSave failed: {value}`)
		end
	end
	session.lastSnapshot = snapshot
	return snapshot
end

-- Order matters: the sciences before the score (its Ciências column) and
-- the stations once the house exists (load waits for the world).
local function apply(player: Player, data: { [string]: any })
	KnowledgeSystem.importSave(player, data.knowledge)
	ScoreSystem.importSave(player, data.score)
	InventorySystem.importSave(player, data.inventory)
	QuestSystem.importSave(player, data.quest)
	CraftingSystem.importSave(player, data.stations)
end

----------------------------------------------------------------------------
-- Load
----------------------------------------------------------------------------

local function letSpawn(player: Player)
	if player.Parent then
		player:SetAttribute("ProgressLoaded", true)
	end
end

local function kick(player: Player, message: string)
	if player.Parent then
		player:Kick(message)
	end
end

local LOAD_FAILED =
	"Não consegui carregar seu progresso agora. Entre de novo daqui a pouco, ele está guardado!"

-- Claims the save and reads it. Returns the data, or nil and why not
-- ("locked", "newer", "error").
local function claim(session: Session, force: boolean): ({ [string]: any }?, string?)
	local activeStore = getStore()
	if not activeStore then
		return nil, "error"
	end
	local result: { [string]: any }? = nil
	local reason: string? = nil
	local ok = withRetry(`load {session.key}`, function()
		activeStore:UpdateAsync(session.key, function(old: any)
			result, reason = nil, nil
			local data: { [string]: any }
			if old == nil then
				data = newProfile()
			elseif typeof(old) ~= "table" then
				reason = "error" -- not ours: leave it alone
				return nil
			else
				data = old
			end
			if typeof(data.version) == "number" and data.version > CURRENT_VERSION then
				reason = "newer" -- written by a newer version of the game
				return nil
			end
			if not force and data.lock ~= nil and not isStale(data.lock) then
				reason = "locked"
				return nil
			end
			local migrated = migrate(data)
			if not migrated then
				reason = "error"
				return nil
			end
			migrated.lock = { session = session.id, time = os.time() }
			result = migrated
			return migrated, { session.userId }
		end)
	end)
	if not ok then
		return nil, "error"
	end
	return result, reason
end

local function stillHere(session: Session): boolean
	return session.player.Parent ~= nil and sessions[session.player] == session and not closing
end

local function load(session: Session)
	local player = session.player
	-- Rejoined this server: let the last visit finish writing first.
	local previous = busy[session.userId]
	local waitUntil = os.clock() + LOCK_WAIT
	while previous and busy[session.userId] == previous and os.clock() < waitUntil do
		task.wait(0.2)
	end
	busy[session.userId] = session
	-- The stations need the house, and nobody spawns before the world anyway.
	World.waitUntilReady()

	local data, reason = nil, nil
	if stillHere(session) then
		data, reason = claim(session, false)
	end
	while reason == "locked" and os.clock() < waitUntil and stillHere(session) do
		task.wait(LOCK_RETRY)
		data, reason = claim(session, false)
	end
	if reason == "locked" and stillHere(session) then
		-- The other server did not let go in time (or crashed): take the
		-- save over. Its next write sees the new lock and stops.
		warn(`[SaveSystem] taking over {session.key} from another server`)
		data, reason = claim(session, true)
	end

	if not data then
		if busy[session.userId] == session then
			busy[session.userId] = nil
		end
		if stillHere(session) then
			kick(
				player,
				if reason == "newer"
					then "O jogo foi atualizado! Entre de novo para continuar de onde parou."
					else LOAD_FAILED
			)
		end
		return
	end

	local loaded = table.clone(data)
	local applied = false
	if stillHere(session) then
		local ok, err = pcall(apply, player, data)
		applied = ok
		if not ok then
			warn(`[SaveSystem] could not apply {session.key}: {err}`)
		end
	end
	if not applied or not stillHere(session) then
		-- Left while loading, or the data could not be used: free the save
		-- untouched.
		release(session)
		if busy[session.userId] == session then
			busy[session.userId] = nil
		end
		if not applied then
			kick(player, LOAD_FAILED)
		end
		return
	end

	-- What was read stays as the fallback for each part.
	for _, name in SECTIONS do
		session.lastSnapshot[name] = loaded[name]
	end
	session.loaded = true
	session.lastSave = os.clock()
	if busy[session.userId] == session then
		busy[session.userId] = nil
	end
	letSpawn(player)
	if typeof(data.savedAt) == "number" then
		NotifySystem.send(player, "Bem-vindo de volta! Seu progresso foi carregado. ✨", "good")
	end
end

----------------------------------------------------------------------------
-- Save
----------------------------------------------------------------------------

-- Writes the player's progress. `final` frees the lock (last save);
-- `taken` is a snapshot already read (the systems may have let go since).
local function save(session: Session, final: boolean, taken: { [string]: any }?): boolean
	local activeStore = getStore()
	if not activeStore or not session.loaded or session.stolen then
		return false
	end
	-- One write of a key at a time.
	while session.saving do
		task.wait(0.2)
	end
	if session.stolen then
		return false
	end
	local okSnapshot, snapshot = pcall(function()
		return taken or snapshotOf(session)
	end)
	if not okSnapshot then
		warn(`[SaveSystem] snapshot of {session.key} failed: {snapshot}`)
		snapshot = session.lastSnapshot
	end
	session.saving = true
	local stolen = false
	local written = false
	local ok = withRetry(`save {session.key}`, function()
		activeStore:UpdateAsync(session.key, function(old: any)
			stolen, written = false, false
			if typeof(old) == "table" then
				if not ownsLock(old, session) and old.lock ~= nil then
					stolen = true -- another server has this player now
					return nil
				end
				if typeof(old.version) == "number" and old.version > CURRENT_VERSION then
					return nil
				end
			end
			local data: { [string]: any } = {
				version = CURRENT_VERSION,
				savedAt = os.time(),
				lock = if final then nil else { session = session.id, time = os.time() },
			}
			for name, value in snapshot do
				data[name] = value
			end
			written = true
			-- The user id goes with the key (Roblox uses it for data
			-- deletion requests).
			return data, { session.userId }
		end)
	end)
	session.saving = false
	session.lastSave = os.clock()
	if stolen then
		session.stolen = true
		warn(`[SaveSystem] {session.key} is now used by another server; not saving here`)
		kick(session.player, "Você entrou no jogo em outro servidor. Seu progresso continua lá!")
	end
	return ok and written
end

local function finish(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	if not session.loaded then
		return -- load() sees the player is gone and frees the save
	end
	-- Read everything now, before the systems drop the player.
	local ok, snapshot = pcall(snapshotOf, session)
	if not ok then
		warn(`[SaveSystem] snapshot of {session.key} failed: {snapshot}`)
		snapshot = session.lastSnapshot
	end
	busy[session.userId] = session
	task.spawn(function()
		save(session, true, snapshot)
		if busy[session.userId] == session then
			busy[session.userId] = nil
		end
	end)
end

----------------------------------------------------------------------------
-- Players
----------------------------------------------------------------------------

local function onPlayerAdded(player: Player)
	if sessions[player] or closing then
		return
	end
	local offReason = disabledReason
	if offReason then
		letSpawn(player)
		task.delay(6, function()
			if player.Parent then
				NotifySystem.send(
					player,
					"Studio: o progresso não está sendo salvo. " .. offReason,
					"warning"
				)
			end
		end)
		return
	end
	local session: Session = {
		player = player,
		userId = player.UserId,
		key = `player_{player.UserId}`,
		id = `{SERVER_ID}:{HttpService:GenerateGUID(false)}`,
		loaded = false,
		stolen = false,
		saving = false,
		lastSave = os.clock(),
		lastSnapshot = {},
	}
	sessions[player] = session
	task.spawn(load, session)
end

local function autosaveLoop()
	while true do
		task.wait(AUTOSAVE_CHECK)
		local now = os.clock()
		for _, session in sessions do
			if session.loaded and not session.saving and now - session.lastSave >= AUTOSAVE then
				task.spawn(save, session, false, nil)
			end
		end
	end
end

local function onClose()
	for _, player in Players:GetPlayers() do
		finish(player)
	end
	closing = true
	local limit = os.clock() + (if IS_STUDIO then STUDIO_SHUTDOWN_WAIT else SHUTDOWN_WAIT)
	while next(busy) ~= nil and os.clock() < limit do
		task.wait(0.1)
	end
end

----------------------------------------------------------------------------
-- Test commands (Studio only)
----------------------------------------------------------------------------

local function registerCommands()
	DevSystem.register("salvar", "salva seu progresso agora", function(player: Player): string?
		if disabledReason then
			return "O salvamento está desligado: " .. disabledReason
		end
		local session = sessions[player]
		if not session or not session.loaded then
			return "Seu progresso ainda está carregando."
		end
		task.spawn(function()
			local ok = save(session, false)
			NotifySystem.send(
				player,
				if ok then "Progresso salvo! 💾" else "Não consegui salvar (veja a saída).",
				if ok then "good" else "warning"
			)
		end)
		return "Salvando..."
	end)

	DevSystem.register(
		"zerar",
		"apaga seu progresso salvo e começa do zero",
		function(player: Player): string?
			local session = sessions[player]
			local blank = newProfile()
			KnowledgeSystem.importSave(player, blank.knowledge)
			ScoreSystem.importSave(player, blank.score)
			InventorySystem.importSave(player, blank.inventory)
			QuestSystem.importSave(player, blank.quest)
			CraftingSystem.importSave(player, blank.stations)
			if session and session.loaded then
				session.lastSnapshot = {}
				task.spawn(save, session, false, nil)
			end
			return "Progresso zerado. Para ver o começo da história, saia e entre de novo."
		end
	)
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function SaveSystem.init()
	registerCommands()
end

function SaveSystem.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(if IS_STUDIO then STUDIO_STORE else LIVE_STORE)
	end)
	if ok then
		store = result
		if IS_STUDIO then
			-- Studio without API access fails on the first real request:
			-- try one read so we know before anyone joins.
			local readOk, err = pcall(function()
				result:GetAsync("probe")
			end)
			if not readOk then
				store = nil
				warn(`[SaveSystem] saving is off in Studio: {err}`)
				disabledReason =
					'Ative "Enable Studio Access to API Services" em Game Settings > Security.'
			end
		end
	elseif IS_STUDIO then
		warn(`[SaveSystem] saving is off in Studio: {result}`)
		disabledReason = "Publique o lugar e ative o acesso às APIs em Game Settings > Security."
	else
		-- Tried again on each load (getStore); until it works players are
		-- asked to rejoin rather than playing without saves.
		warn(`[SaveSystem] GetDataStore failed: {result}`)
	end
	-- World spawns players only after ProgressLoaded while this is set.
	Workspace:SetAttribute("SaveSystemActive", true)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(finish)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	game:BindToClose(onClose)
	autosaveLoop()
end

-- True once the player's saved progress is in place (or saving is off).
function SaveSystem.isLoaded(player: Player): boolean
	return player:GetAttribute("ProgressLoaded") == true
end

return SaveSystem
