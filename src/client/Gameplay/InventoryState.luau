--!strict
-- The local player's backpack as the server last described it
-- ("Inventory.Sync"), for the hotbar, the Mochila and the crafting menu.
-- Read it freely; change it only by asking the server (select, setSlot).
--
--   InventoryState.start() -- once, from a controller's start()
--   InventoryState.changed:Connect(function() ... end)
--   InventoryState.count("pedra"), InventoryState.getEquipped()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local HOTBAR_SIZE = 5
-- After choosing a slot, trust our own choice for this long, so an older
-- message from the server does not make the highlight jump back.
local SELECT_GRACE = 0.6

local InventoryState = {
	HOTBAR_SIZE = HOTBAR_SIZE,
	counts = {} :: { [string]: number },
	hotbar = table.create(HOTBAR_SIZE, "") :: { string },
	selected = 1,
	ready = false,
	-- Fires after every change (a new sync or a local selection).
	changed = Signal.new() :: Signal.Signal<()>,
}

local started = false
local selectRemote: RemoteEvent? = nil
local setSlotRemote: RemoteEvent? = nil
local serverSelected = 1
local localSelectUntil = 0

local function apply(snapshot: unknown)
	if typeof(snapshot) ~= "table" then
		return
	end
	local data = snapshot :: any
	local counts: { [string]: number } = {}
	if typeof(data.counts) == "table" then
		for id, count in data.counts do
			if typeof(id) == "string" and typeof(count) == "number" and count > 0 then
				counts[id] = count
			end
		end
	end
	local hotbar: { string } = table.create(HOTBAR_SIZE, "")
	if typeof(data.hotbar) == "table" then
		for slot = 1, HOTBAR_SIZE do
			local id = data.hotbar[slot]
			hotbar[slot] = if typeof(id) == "string" then id else ""
		end
	end
	if typeof(data.selected) == "number" then
		serverSelected = math.clamp(math.floor(data.selected), 1, HOTBAR_SIZE)
	end

	InventoryState.counts = counts
	InventoryState.hotbar = hotbar
	if os.clock() >= localSelectUntil then
		InventoryState.selected = serverSelected
	end
	InventoryState.ready = true
	InventoryState.changed:Fire()
end

function InventoryState.start()
	if started then
		return
	end
	started = true
	selectRemote = Net.event("Inventory.SelectSlot")
	setSlotRemote = Net.event("Inventory.SetSlot")
	Net.event("Inventory.Sync").OnClientEvent:Connect(apply)
	Net.event("Inventory.RequestSync"):FireServer()
end

function InventoryState.count(id: string): number
	return InventoryState.counts[id] or 0
end

-- The item in the selected slot, if we have at least one.
function InventoryState.getEquipped(): string?
	local id = InventoryState.hotbar[InventoryState.selected]
	if id and id ~= "" and InventoryState.count(id) >= 1 then
		return id
	end
	return nil
end

-- Selects a hotbar slot (1..5). Shown at once; the server confirms.
function InventoryState.select(slot: number)
	local remote = selectRemote
	if not remote or slot < 1 or slot > HOTBAR_SIZE or slot ~= math.floor(slot) then
		return
	end
	if slot ~= InventoryState.selected then
		InventoryState.selected = slot
		InventoryState.changed:Fire()
	end
	localSelectUntil = os.clock() + SELECT_GRACE
	remote:FireServer(slot)
	-- If the server disagreed meanwhile, show what it says once the grace
	-- time is over.
	task.delay(SELECT_GRACE + 0.05, function()
		if os.clock() >= localSelectUntil and InventoryState.selected ~= serverSelected then
			InventoryState.selected = serverSelected
			InventoryState.changed:Fire()
		end
	end)
end

-- Puts an id in a hotbar slot ("" empties it).
function InventoryState.setSlot(slot: number, id: string)
	local remote = setSlotRemote
	if remote then
		remote:FireServer(slot, id)
	end
end

function InventoryState.slotOf(id: string): number?
	return table.find(InventoryState.hotbar, id)
end

return InventoryState
