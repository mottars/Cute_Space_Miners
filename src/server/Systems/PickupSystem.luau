--!strict
-- Loose things on the ground (tag Pickup: sticks, pebbles, fruit) get a
-- "Pegar" prompt. Picking one up gives Resource × Count, hides it, and it
-- grows back a minute or two later.
--
-- Optional attribute NoRespawn = true: the pickup is destroyed instead of
-- coming back (for one-off drops, like scrap from a defeated drone).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local InventorySystem = require(script.Parent.InventorySystem)
local NotifySystem = require(script.Parent.NotifySystem)
local World = require(script.Parent.World)

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local PlayerCheck = require(Gameplay:WaitForChild("PlayerCheck"))
local Prompts = require(Gameplay:WaitForChild("Prompts"))
local Visibility = require(Gameplay:WaitForChild("Visibility"))

local PICKUP_DISTANCE = 10
local DISTANCE_SLACK = 4 -- extra studs the server allows for lag
local RESPAWN_MIN = 60 -- seconds
local RESPAWN_MAX = 120
local MAX_COUNT = 50 -- a single pickup never gives more than this

local PickupSystem = {}

local canPick = Net.rateLimiter(6)

local function readResource(pickup: Instance): (string?, number)
	local resourceId = pickup:GetAttribute("Resource")
	if typeof(resourceId) ~= "string" or not GameData.isThing(resourceId) then
		return nil, 0
	end
	local count = pickup:GetAttribute("Count")
	local amount = if typeof(count) == "number" and PlayerCheck.isFinite(count)
		then math.clamp(math.floor(count), 1, MAX_COUNT)
		else 1
	return resourceId, amount
end

local function setupPickup(pickup: Instance): (() -> ())?
	local host = Prompts.hostPart(pickup)
	if not host then
		return nil
	end
	local resourceId = readResource(pickup)
	if not resourceId then
		warn(`[PickupSystem] {pickup:GetFullName()} has no valid Resource attribute`)
	end
	local prompt = Prompts.create(host, {
		actionText = "Pegar",
		objectText = if resourceId then GameData.displayName(resourceId) else "",
		distance = PICKUP_DISTANCE,
		name = "PickupPrompt",
	})

	local alive = true
	local hidden = false

	local triggered = prompt.Triggered:Connect(function(player)
		if hidden or not canPick(player) then
			return
		end
		local root = PlayerCheck.getRoot(player)
		if
			not root
			or PlayerCheck.distanceTo(root.Position, host) > PICKUP_DISTANCE + DISTANCE_SLACK
		then
			return
		end
		local id, count = readResource(pickup)
		if not id or not InventorySystem.add(player, id, count) then
			return
		end
		NotifySystem.send(player, `+{count} {GameData.displayName(id)}`, "item")

		if pickup:GetAttribute("NoRespawn") == true then
			pickup:Destroy()
			return
		end
		hidden = true
		prompt.Enabled = false
		Visibility.hide(pickup)
		task.delay(PlayerCheck.randomDelay(RESPAWN_MIN, RESPAWN_MAX), function()
			if not alive or pickup.Parent == nil then
				return
			end
			Visibility.show(pickup)
			prompt.Enabled = true
			hidden = false
		end)
	end)

	local attribute = pickup:GetAttributeChangedSignal("Resource"):Connect(function()
		local id = readResource(pickup)
		prompt.ObjectText = if id then GameData.displayName(id) else ""
	end)

	return function()
		alive = false
		triggered:Disconnect()
		attribute:Disconnect()
		Visibility.forget(pickup)
		if prompt.Parent then
			prompt:Destroy()
		end
	end
end

function PickupSystem.start()
	World.waitUntilReady()
	Prompts.watchTag(Tags.Pickup, setupPickup)
end

return PickupSystem
