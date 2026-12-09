--!strict
-- Locked doors (tag LockedDoor): shut for everyone until a villager gives
-- you the key, which sets your attribute "Unlocked_<Room>". Opening is done
-- here, only for you: the door stops blocking your character and turns
-- see-through. Walking into a shut door tells you who has the key.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local Client = script.Parent.Parent
local Notify = require(Client:WaitForChild("UI"):WaitForChild("Notify"))

local LockedDoorController = {}

local HINT_GAP = 4 -- seconds between "it's locked" messages

local player = Players.LocalPlayer
local lastHint = 0

local function isUnlocked(door: Instance): boolean
	local room = door:GetAttribute("Room")
	return typeof(room) == "string" and player:GetAttribute("Unlocked_" .. room) == true
end

local function refresh(door: Instance)
	if not door:IsA("BasePart") then
		return
	end
	local open = isUnlocked(door)
	door.CanCollide = not open
	door.CanQuery = not open -- an open door does not hide the books behind it
	door.Transparency = if open then 0.85 else 0
end

local function watch(door: Instance)
	refresh(door)
	if not door:IsA("BasePart") then
		return
	end
	door.Touched:Connect(function(hit: BasePart)
		local character = player.Character
		if not character or not hit:IsDescendantOf(character) or isUnlocked(door) then
			return
		end
		local now = os.clock()
		if now - lastHint < HINT_GAP then
			return
		end
		lastHint = now
		local hint = door:GetAttribute("Hint")
		Notify.show(
			if typeof(hint) == "string" then hint else "Esta porta está trancada.",
			"warning"
		)
	end)
end

function LockedDoorController.start()
	for _, door in CollectionService:GetTagged(Tags.LockedDoor) do
		watch(door)
	end
	CollectionService:GetInstanceAddedSignal(Tags.LockedDoor):Connect(watch)
	player.AttributeChanged:Connect(function(name: string)
		if string.sub(name, 1, 9) == "Unlocked_" then
			for _, door in CollectionService:GetTagged(Tags.LockedDoor) do
				refresh(door)
			end
		end
	end)
end

return LockedDoorController
