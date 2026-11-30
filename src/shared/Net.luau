--!strict
-- Client <-> server remotes, created on demand by name.
--
--   Net.event("Inventory.Changed")  -> RemoteEvent
--   Net.func("Craft.Request")       -> RemoteFunction
--
-- The server creates a remote the first time it asks for it; the client
-- waits for it to appear. Remotes live in ReplicatedStorage.Remotes.
-- Name them "<System>.<What>" and list every remote, with its arguments, in
-- docs/ARCHITECTURE.md.
--
-- SECURITY: anything a client sends can be forged by an exploiter. Server
-- handlers must check every argument's type and range, rate-limit, and
-- re-check game rules (distance, inventory, cooldowns) on the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"
local CLIENT_WAIT_SECONDS = 60

local Net = {}

local function getFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if IS_SERVER then
		local folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
		return folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local function getRemote(name: string, className: string): Instance
	local folder = getFolder()
	local existing = folder:FindFirstChild(name)
	if existing then
		assert(existing.ClassName == className, `Remote {name} is a {existing.ClassName}`)
		return existing
	end
	if IS_SERVER then
		local remote = Instance.new(className :: any)
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	local found = folder:WaitForChild(name, CLIENT_WAIT_SECONDS)
	assert(found, `Remote {name} never appeared; the server must create it in init()`)
	return found
end

function Net.event(name: string): RemoteEvent
	return getRemote(name, "RemoteEvent") :: RemoteEvent
end

function Net.unreliable(name: string): UnreliableRemoteEvent
	return getRemote(name, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

function Net.func(name: string): RemoteFunction
	return getRemote(name, "RemoteFunction") :: RemoteFunction
end

-- Server helper: a simple per-player rate limit. Returns a function that
-- answers true when the player may act now.
--   local canMine = Net.rateLimiter(8) -- at most 8 calls per second
--   if not canMine(player) then return end
function Net.rateLimiter(perSecond: number): (Player) -> boolean
	local interval = 1 / perSecond
	local nextAllowed: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
	return function(player: Player): boolean
		local now = os.clock()
		local allowedAt = nextAllowed[player] or 0
		-- Allow short bursts of up to 3 calls.
		if now + interval * 3 < allowedAt then
			return false
		end
		nextAllowed[player] = math.max(allowedAt, now) + interval
		return true
	end
end

return Net
