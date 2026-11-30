--!strict
-- Lets any server system show a short message to a player:
--   NotifySystem.send(player, "+3 Pedra", "item")
--   NotifySystem.sendAll("Um buraco de minhoca se abriu no céu!", "bad")
-- Kinds: "info" | "good" | "warning" | "bad" | "science" | "item".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local NotifySystem = {}

local remote: RemoteEvent? = nil

local function getRemote(): RemoteEvent
	local existing = remote
	if existing then
		return existing
	end
	local created = Net.event("Notify.Show")
	remote = created
	return created
end

function NotifySystem.init()
	getRemote()
end

function NotifySystem.send(player: Player, text: string, kind: string?)
	getRemote():FireClient(player, text, kind or "info")
end

function NotifySystem.sendAll(text: string, kind: string?)
	getRemote():FireAllClients(text, kind or "info")
end

return NotifySystem
