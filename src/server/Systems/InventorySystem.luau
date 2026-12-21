--!strict
-- Every player's backpack: how many of each resource and item they carry, a
-- hotbar of 5 slots and the selected slot. The server owns it; clients get
-- a full copy ("Inventory.Sync") whenever it changes and can only ask to
-- select a slot or put something they own in a slot.
--
-- Resources and items share one id space (GameData.isThing). A new tool,
-- weapon or consumable goes into the first empty hotbar slot by itself.
-- The equipped item (the one in the selected slot, if you have at least
-- one) is shown in the character's right hand for everyone.
--
-- Saved with the rest of the progress (SaveSystem, through exportSave and
-- importSave).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local DevSystem = require(script.Parent.DevSystem)

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local HeldItemModels = require(Gameplay:WaitForChild("HeldItemModels"))
local PlayerCheck = require(Gameplay:WaitForChild("PlayerCheck"))
local SaveData = require(Gameplay:WaitForChild("SaveData"))

local HOTBAR_SIZE = 5
local MAX_COUNT = 9999 -- per id
-- Item categories that go to the hotbar by themselves.
local HOTBAR_CATEGORIES: { [string]: boolean } = {
	ferramenta = true,
	arma = true,
	consumivel = true,
}
-- Resources you can use from the hotbar (eat a fruit).
local HOTBAR_RESOURCES: { [string]: boolean } = {
	fruta = true,
}
local HAND_WAIT_SECONDS = 10

export type Snapshot = {
	counts: { [string]: number },
	hotbar: { string }, -- HOTBAR_SIZE ids, "" = empty
	selected: number,
}

type State = {
	counts: { [string]: number },
	hotbar: { string },
	selected: number,
	equipped: string?,
	heldModel: Model?,
	heldCharacter: Model?, -- the character the hand model is welded to
	syncQueued: boolean,
	characterConnection: RBXScriptConnection?,
}

local InventorySystem = {}

InventorySystem.HOTBAR_SIZE = HOTBAR_SIZE
-- (player, id, newCount) after every change of a count.
InventorySystem.changed = Signal.new() :: Signal.Signal<Player, string, number>
-- (player, itemId or nil) when the item in the hand changes.
InventorySystem.equippedChanged = Signal.new() :: Signal.Signal<Player, string?>

local states: { [Player]: State } = {}
local syncRemote: RemoteEvent? = nil
local heldFolder: Folder? = nil

----------------------------------------------------------------------------
-- Sync to the client
----------------------------------------------------------------------------

local function snapshot(state: State): Snapshot
	return {
		counts = table.clone(state.counts),
		hotbar = table.clone(state.hotbar),
		selected = state.selected,
	}
end

local function sendSync(player: Player)
	local state = states[player]
	local remote = syncRemote
	if not state or not remote then
		return
	end
	state.syncQueued = false
	remote:FireClient(player, snapshot(state))
end

-- Several changes in the same frame (crafting removes many ingredients)
-- go out as one message.
local function queueSync(player: Player, state: State)
	if state.syncQueued then
		return
	end
	state.syncQueued = true
	task.defer(sendSync, player)
end

----------------------------------------------------------------------------
-- The item in the hand
----------------------------------------------------------------------------

local function getHeldFolder(): Folder
	local existing = heldFolder
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "HeldItems"
	folder.Parent = Workspace
	heldFolder = folder
	return folder
end

local function clearHeld(state: State)
	local model = state.heldModel
	state.heldModel = nil
	state.heldCharacter = nil
	if model then
		model:Destroy()
	end
end

-- Builds the hand model for the equipped item. It lives outside the
-- character (in Workspace.HeldItems), welded to the hand.
local function refreshHeld(player: Player, state: State)
	clearHeld(state)
	local id = state.equipped
	local character = player.Character
	if not id or not character or character.Parent == nil then
		return
	end
	local hand = HeldItemModels.findHand(character)
	if not hand then
		return
	end
	local model = HeldItemModels.build(id)
	if not model then
		return
	end
	model.Name = `{player.Name}_{id}`
	model:SetAttribute("OwnerUserId", player.UserId)
	HeldItemModels.attach(model, hand)
	model.Parent = getHeldFolder()
	state.heldModel = model
	state.heldCharacter = character
end

local function computeEquipped(state: State): string?
	local id = state.hotbar[state.selected]
	if id and id ~= "" and (state.counts[id] or 0) >= 1 then
		return id
	end
	return nil
end

local function updateEquipped(player: Player, state: State)
	local equipped = computeEquipped(state)
	if equipped == state.equipped then
		return
	end
	state.equipped = equipped
	refreshHeld(player, state)
	InventorySystem.equippedChanged:Fire(player, equipped)
end

local function wantsHotbar(id: string): boolean
	if HOTBAR_RESOURCES[id] then
		return true
	end
	local item = GameData.items[id]
	return item ~= nil and HOTBAR_CATEGORIES[item.category] == true
end

local function autoFill(state: State, id: string)
	if table.find(state.hotbar, id) then
		return
	end
	for slot = 1, HOTBAR_SIZE do
		if state.hotbar[slot] == "" then
			state.hotbar[slot] = id
			return
		end
	end
end

----------------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------------

-- Gives `count` of a resource or item. False if the id is unknown, the
-- count is not positive or the player has no backpack (left the game).
function InventorySystem.add(player: Player, id: string, count: number): boolean
	local state = states[player]
	if not state or typeof(id) ~= "string" or not GameData.isThing(id) then
		return false
	end
	if not PlayerCheck.isFinite(count) then
		return false
	end
	local amount = math.floor(count)
	if amount < 1 then
		return false
	end
	local previous = state.counts[id] or 0
	local newCount = math.min(previous + amount, MAX_COUNT)
	if newCount == previous then
		return false
	end
	state.counts[id] = newCount
	if previous == 0 and wantsHotbar(id) then
		autoFill(state, id)
	end
	updateEquipped(player, state)
	queueSync(player, state)
	InventorySystem.changed:Fire(player, id, newCount)
	return true
end

-- Takes `count` away; all or nothing.
function InventorySystem.remove(player: Player, id: string, count: number): boolean
	local state = states[player]
	if not state or typeof(id) ~= "string" or not PlayerCheck.isFinite(count) then
		return false
	end
	local amount = math.floor(count)
	if amount < 1 then
		return false
	end
	local previous = state.counts[id] or 0
	if previous < amount then
		return false
	end
	local newCount = previous - amount
	state.counts[id] = if newCount > 0 then newCount else nil
	updateEquipped(player, state)
	queueSync(player, state)
	InventorySystem.changed:Fire(player, id, newCount)
	return true
end

-- True when the player has at least these counts ({ [id] = count }).
function InventorySystem.has(player: Player, costs: { [string]: number }): boolean
	local state = states[player]
	if not state then
		return false
	end
	for id, need in costs do
		if (state.counts[id] or 0) < need then
			return false
		end
	end
	return true
end

-- Takes several things at once (a recipe, a research cost); all or nothing.
-- Every count changes before any `changed` listener runs.
function InventorySystem.removeMany(player: Player, costs: { [string]: number }): boolean
	local state = states[player]
	if not state then
		return false
	end
	for _, need in costs do
		if not PlayerCheck.isInteger(need, 1, MAX_COUNT) then
			return false
		end
	end
	if not InventorySystem.has(player, costs) then
		return false
	end
	local changes: { [string]: number } = {}
	for id, need in costs do
		local newCount = (state.counts[id] or 0) - need
		state.counts[id] = if newCount > 0 then newCount else nil
		changes[id] = newCount
	end
	updateEquipped(player, state)
	queueSync(player, state)
	for id, newCount in changes do
		InventorySystem.changed:Fire(player, id, newCount)
	end
	return true
end

function InventorySystem.count(player: Player, id: string): number
	local state = states[player]
	return if state then state.counts[id] or 0 else 0
end

-- The item in the selected hotbar slot, if the player has at least one.
function InventorySystem.getEquipped(player: Player): string?
	local state = states[player]
	return if state then computeEquipped(state) else nil
end

-- A copy of everything the player carries ({ [id] = count }).
function InventorySystem.getAll(player: Player): { [string]: number }
	local state = states[player]
	return if state then table.clone(state.counts) else {}
end

function InventorySystem.getHotbar(player: Player): { string }
	local state = states[player]
	return if state then table.clone(state.hotbar) else table.create(HOTBAR_SIZE, "")
end

-- Empties the backpack and the hotbar.
function InventorySystem.clear(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local removed = state.counts
	state.counts = {}
	state.hotbar = table.create(HOTBAR_SIZE, "")
	updateEquipped(player, state)
	queueSync(player, state)
	for id in removed do
		InventorySystem.changed:Fire(player, id, 0)
	end
end

----------------------------------------------------------------------------
-- Saving (SaveSystem)
----------------------------------------------------------------------------

-- What to save for the player, or nil when they have no backpack.
function InventorySystem.exportSave(player: Player): Snapshot?
	local state = states[player]
	return if state then snapshot(state) else nil
end

local onPlayerAdded: (Player) -> ()

-- Replaces the backpack with saved data. Unknown ids are dropped. Does not
-- fire `changed`: nothing was collected, it was already there.
function InventorySystem.importSave(player: Player, data: unknown)
	onPlayerAdded(player)
	local state = states[player]
	if not state then
		return
	end
	local saved: { [string]: any } = if typeof(data) == "table" then data :: any else {}
	state.counts = SaveData.counts(saved.counts, MAX_COUNT, GameData.isThing)
	local hotbar = table.create(HOTBAR_SIZE, "")
	if typeof(saved.hotbar) == "table" then
		for slot = 1, HOTBAR_SIZE do
			local id = (saved.hotbar :: { any })[slot]
			if typeof(id) == "string" and state.counts[id] and not table.find(hotbar, id) then
				hotbar[slot] = id
			end
		end
	end
	state.hotbar = hotbar
	state.selected = SaveData.integer(saved.selected, 1, HOTBAR_SIZE, 1)
	updateEquipped(player, state)
	queueSync(player, state)
end

----------------------------------------------------------------------------
-- Remotes
----------------------------------------------------------------------------

local canSelect = Net.rateLimiter(12)
local canSetSlot = Net.rateLimiter(6)
local canRequestSync = Net.rateLimiter(1)

local function onSelectSlot(player: Player, slot: unknown)
	local state = states[player]
	if not state or not canSelect(player) or not PlayerCheck.isInteger(slot, 1, HOTBAR_SIZE) then
		return
	end
	state.selected = slot :: number
	updateEquipped(player, state)
	queueSync(player, state)
end

local function onSetSlot(player: Player, slot: unknown, id: unknown)
	local state = states[player]
	if not state or not canSetSlot(player) then
		return
	end
	if not PlayerCheck.isInteger(slot, 1, HOTBAR_SIZE) or typeof(id) ~= "string" then
		return
	end
	local index = slot :: number
	if id ~= "" then
		if #id > 64 or not GameData.isThing(id) or (state.counts[id] or 0) < 1 then
			return
		end
		-- One slot per id: moving it clears the old slot.
		local oldSlot = table.find(state.hotbar, id)
		if oldSlot then
			state.hotbar[oldSlot] = ""
		end
	end
	state.hotbar[index] = id
	updateEquipped(player, state)
	queueSync(player, state)
end

local function onRequestSync(player: Player)
	if canRequestSync(player) then
		sendSync(player)
	end
end

----------------------------------------------------------------------------
-- Players
----------------------------------------------------------------------------

-- Characters can arrive before their hands do: wait a little for them.
local function onCharacterAdded(player: Player, character: Model)
	local state = states[player]
	if not state then
		return
	end
	clearHeld(state)
	local previous = state.characterConnection
	if previous then
		previous:Disconnect()
	end
	-- If the character is destroyed without a respawn, drop the hand model
	-- too (it is welded to the hand, outside the character).
	state.characterConnection = character.AncestryChanged:Connect(function()
		if character.Parent == nil and state.heldCharacter == character then
			clearHeld(state)
		end
	end)
	-- CharacterAdded fires before the character is in the Workspace.
	local waited = 0
	while
		waited < HAND_WAIT_SECONDS
		and (not character:IsDescendantOf(Workspace) or not HeldItemModels.findHand(character))
	do
		waited += task.wait(0.2)
	end
	if player.Character == character and states[player] == state then
		refreshHeld(player, state)
	end
end

function onPlayerAdded(player: Player)
	if states[player] or player.Parent == nil then
		return
	end
	local state: State = {
		counts = {},
		hotbar = table.create(HOTBAR_SIZE, ""),
		selected = 1,
		equipped = nil,
		heldModel = nil,
		heldCharacter = nil,
		syncQueued = false,
		characterConnection = nil,
	}
	states[player] = state
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		if states[player] == state then
			clearHeld(state)
		end
	end)
	local character = player.Character
	if character then
		task.spawn(onCharacterAdded, player, character)
	end
	queueSync(player, state)
end

local function onPlayerRemoving(player: Player)
	local state = states[player]
	if not state then
		return
	end
	-- Deferred, so SaveSystem can still read the backpack on its way out.
	task.defer(function()
		if states[player] == state then
			states[player] = nil
		end
	end)
	clearHeld(state)
	local connection = state.characterConnection
	if connection then
		connection:Disconnect()
	end
end

----------------------------------------------------------------------------
-- Test commands (Studio only)
----------------------------------------------------------------------------

local function findIds(text: string): { string }
	local found = {}
	for _, list in { GameData.itemList :: { any }, GameData.resourceList :: { any } } do
		for _, entry in list do
			if string.find(entry.id, text, 1, true) and #found < 6 then
				table.insert(found, entry.id)
			end
		end
	end
	return found
end

local function registerCommands()
	DevSystem.register(
		"dar",
		"dá um item ou recurso: /dar picareta_pedra 1",
		function(player, args)
			local id = args[1]
			if not id then
				return "Use: /dar <id> [quantidade]"
			end
			if not GameData.isThing(id) then
				local similar = findIds(id)
				if #similar > 0 then
					return `Não conheço "{id}". Você quis dizer: {table.concat(similar, ", ")}?`
				end
				return `Não conheço "{id}".`
			end
			local count = tonumber(args[2] or "1")
			if not count or not PlayerCheck.isInteger(count, 1, MAX_COUNT) then
				return `Quantidade inválida (1 a {MAX_COUNT}).`
			end
			InventorySystem.add(player, id, count)
			return `Você ganhou {count} {GameData.displayName(id)}.`
		end
	)

	DevSystem.register("inventario", "mostra tudo o que você carrega", function(player)
		local lines = {}
		for id, count in InventorySystem.getAll(player) do
			table.insert(lines, `{GameData.displayName(id)} ×{count}`)
		end
		table.sort(lines)
		if #lines == 0 then
			return "A mochila está vazia."
		end
		return table.concat(lines, ", ")
	end)

	DevSystem.register("limpar", "esvazia a mochila e a barra", function(player)
		InventorySystem.clear(player)
		return "Mochila vazia."
	end)
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function InventorySystem.init()
	syncRemote = Net.event("Inventory.Sync")
	Net.event("Inventory.SelectSlot").OnServerEvent:Connect(onSelectSlot)
	Net.event("Inventory.SetSlot").OnServerEvent:Connect(onSetSlot)
	Net.event("Inventory.RequestSync").OnServerEvent:Connect(onRequestSync)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	registerCommands()
end

return InventorySystem
