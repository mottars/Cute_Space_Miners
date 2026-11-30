--!strict
-- The sciences the local player knows, as the server last described them
-- ("Knowledge.Sync"): known ids, feat counters and discoveries waiting for
-- their requirements.
--
--   KnowledgeState.start() -- once, from a controller's start()
--   KnowledgeState.knows("ceramica")
--   KnowledgeState.research("criogenia") -- asks the server

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local KnowledgeState = {
	known = {} :: { [string]: boolean },
	feats = {} :: { [string]: number },
	pending = {} :: { [string]: boolean },
	ready = false,
	changed = Signal.new() :: Signal.Signal<()>,
}

local started = false
local researchRemote: RemoteEvent? = nil

local function toSet(list: unknown): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if typeof(list) == "table" then
		for _, id in list :: { any } do
			if typeof(id) == "string" then
				set[id] = true
			end
		end
	end
	return set
end

local function apply(snapshot: unknown)
	if typeof(snapshot) ~= "table" then
		return
	end
	local data = snapshot :: any
	KnowledgeState.known = toSet(data.known)
	KnowledgeState.pending = toSet(data.pending)
	local feats: { [string]: number } = {}
	if typeof(data.feats) == "table" then
		for id, count in data.feats do
			if typeof(id) == "string" and typeof(count) == "number" then
				feats[id] = count
			end
		end
	end
	KnowledgeState.feats = feats
	KnowledgeState.ready = true
	KnowledgeState.changed:Fire()
end

function KnowledgeState.start()
	if started then
		return
	end
	started = true
	researchRemote = Net.event("Knowledge.Research")
	Net.event("Knowledge.Sync").OnClientEvent:Connect(apply)
	Net.event("Knowledge.RequestSync"):FireServer()
end

function KnowledgeState.knows(scienceId: string): boolean
	return KnowledgeState.known[scienceId] == true
end

-- True when every science this one needs is known.
function KnowledgeState.requiresMet(science: GameData.Science): boolean
	for _, required in science.requires do
		if not KnowledgeState.known[required] then
			return false
		end
	end
	return true
end

function KnowledgeState.countKnown(): number
	local count = 0
	for _ in KnowledgeState.known do
		count += 1
	end
	return count
end

function KnowledgeState.research(scienceId: string)
	local remote = researchRemote
	if remote then
		remote:FireServer(scienceId)
	end
end

return KnowledgeState
