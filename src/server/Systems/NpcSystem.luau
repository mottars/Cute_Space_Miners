--!strict
-- The villagers: builds one NPC at each NpcSpawn marker (attribute NpcId),
-- or near the village when the world has no marker for it, and runs the
-- conversations.
--
-- Talking: the NPC's ProximityPrompt ("Conversar") opens a dialog. The
-- server sends "Dialog.Show" with the NPC's lines and choices and a token;
-- the client answers "Dialog.Choose" (token, choice number, 0 = goodbye).
-- The server checks that the token is the player's open dialog and that the
-- player is still close, then runs the choice. "Dialog.Close" tells the
-- client the talk is over (walked away, or nothing more to say).
--
-- API: NpcSystem.talked (Signal<Player, string>), NpcSystem.getNpc(id)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local StoryLib = script.Parent.Parent:WaitForChild("Story")
local Dialogs = require(StoryLib:WaitForChild("Dialogs"))
local Folders = require(StoryLib:WaitForChild("Folders"))
local Ground = require(StoryLib:WaitForChild("Ground"))
local NpcBuilder = require(StoryLib:WaitForChild("NpcBuilder"))
local NpcData = require(StoryLib:WaitForChild("NpcData"))
local Types = require(StoryLib:WaitForChild("Types"))

local QuestSystem = require(script.Parent:WaitForChild("QuestSystem"))
local World = require(script.Parent:WaitForChild("World"))

local PROMPT_DISTANCE = 10
local TALK_RANGE = 16 -- the server accepts a little more than the prompt
local WALK_AWAY = 24 -- the talk ends beyond this
local TALK_COOLDOWN = 0.4
local MARKER_WAIT = 3 -- seconds to wait for the world's markers before using fallback spots
local FALLBACK_RADIUS = 24 -- studs from the village centre

type Spawned = {
	info: NpcData.Npc,
	model: Model,
	root: BasePart,
	rootHeight: number,
	atMarker: boolean,
}

type Session = {
	npcId: string,
	node: Types.DialogNode,
	token: number,
}

local NpcSystem = {}

-- Fires (player, npcId) when a player starts talking to an NPC.
NpcSystem.talked = Signal.new() :: Signal.Signal<Player, string>

local showRemote: RemoteEvent
local chooseRemote: RemoteEvent
local closeRemote: RemoteEvent
local canChoose = Net.rateLimiter(8)

local spawned: { [string]: Spawned } = {}
local sessions: { [Player]: Session } = {}
local lastTalk: { [Player]: number } = {}
local nextToken = 0

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("PVInstance") then
		return instance:GetPivot().Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	end
	return nil
end

local function lookOf(instance: Instance): Vector3?
	if instance:IsA("PVInstance") then
		return instance:GetPivot().LookVector
	elseif instance:IsA("Attachment") then
		return instance.WorldCFrame.LookVector
	end
	return nil
end

local function villageCenter(): Vector3
	local marker = CollectionService:GetTagged(Tags.VillageCenter)[1]
	local position = if marker then positionOf(marker) else nil
	return position or Ground.at(Vector3.yAxis)
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil
	end
	return root
end

-- Stands an NPC on the ground at `position`, looking along `look`.
local function place(entry: Spawned, position: Vector3, look: Vector3?)
	local ground = Ground.below(position, 6, 30) or position
	local up = Ground.up(ground)
	local facing = if look then VectorMath.tangent(look, up) else Vector3.zero
	if facing.Magnitude < 0.5 then
		facing = VectorMath.tangent(villageCenter() - ground, up)
	end
	if facing.Magnitude < 0.5 then
		facing = VectorMath.anyPerpendicular(up)
	end
	entry.model:PivotTo(VectorMath.lookAlong(ground + up * entry.rootHeight, facing, up))
end

----------------------------------------------------------------------------
-- Dialogs
----------------------------------------------------------------------------

local function endSession(player: Player, tellClient: boolean)
	if sessions[player] then
		sessions[player] = nil
		if tellClient then
			closeRemote:FireClient(player)
		end
	end
end

local function show(player: Player, npcId: string, node: Types.DialogNode)
	local info = NpcData.byId[npcId]
	if not info then
		return
	end
	nextToken += 1
	sessions[player] = { npcId = npcId, node = node, token = nextToken }
	local choices: { string } = {}
	for index, choice in node.choices or {} do
		if index > 3 then
			break
		end
		table.insert(choices, choice.text)
	end
	showRemote:FireClient(player, {
		npcId = npcId,
		name = info.name,
		role = info.role,
		color = info.accent,
		lines = node.lines,
		choices = choices,
		token = nextToken,
	})
end

local function closeEnough(player: Player, npcId: string, range: number): boolean
	local entry = spawned[npcId]
	local root = aliveRoot(player)
	return entry ~= nil and root ~= nil and (root.Position - entry.root.Position).Magnitude <= range
end

-- The NPC turns to look at the player.
local function face(entry: Spawned, target: Vector3)
	local position = entry.root.Position
	local up = Ground.up(position)
	local look = VectorMath.tangent(target - position, up)
	if look.Magnitude > 0.5 then
		entry.model:PivotTo(VectorMath.lookAlong(position, look, up))
	end
end

local function talk(player: Player, npcId: string)
	local now = os.clock()
	if now - (lastTalk[player] or 0) < TALK_COOLDOWN then
		return
	end
	lastTalk[player] = now
	local entry = spawned[npcId]
	local root = aliveRoot(player)
	if not entry or not root or not closeEnough(player, npcId, TALK_RANGE) then
		return
	end
	face(entry, root.Position)
	local ok, node = pcall(Dialogs.root, npcId, QuestSystem.context(player))
	if not ok then
		warn("[NpcSystem] dialog failed:", node)
		return
	end
	NpcSystem.talked:Fire(player, npcId)
	show(player, npcId, node)
end

local function onChoose(player: Player, tokenValue: unknown, choiceValue: unknown)
	if not canChoose(player) then
		return
	end
	if typeof(tokenValue) ~= "number" or typeof(choiceValue) ~= "number" then
		return
	end
	local session = sessions[player]
	if not session or session.token ~= tokenValue then
		return
	end
	if choiceValue ~= math.floor(choiceValue) then
		return
	end
	local choices = session.node.choices or {}
	if choiceValue == 0 then
		-- Goodbye: the client has closed the panel already.
		endSession(player, false)
		return
	end
	local choice = choices[choiceValue]
	if choiceValue < 1 or choiceValue > 3 or not choice then
		return
	end
	if not closeEnough(player, session.npcId, TALK_RANGE) then
		endSession(player, true)
		return
	end
	local run = choice.run
	if not run then
		endSession(player, true)
		return
	end
	local ok, nextNode = pcall(run, player)
	if ok and nextNode then
		show(player, session.npcId, nextNode)
	else
		if not ok then
			warn("[NpcSystem] dialog choice failed:", nextNode)
		end
		endSession(player, true)
	end
end

----------------------------------------------------------------------------
-- Spawning
----------------------------------------------------------------------------

local function makePrompt(entry: Spawned)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = "Conversar"
	prompt.ObjectText = entry.info.name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = entry.root
	local npcId = entry.info.id
	prompt.Triggered:Connect(function(player: Player)
		talk(player, npcId)
	end)
end

local function spawnNpc(info: NpcData.Npc, position: Vector3, look: Vector3?, atMarker: boolean)
	local model, rootHeight = NpcBuilder.build(info)
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return
	end
	local entry: Spawned = {
		info = info,
		model = model,
		root = root,
		rootHeight = rootHeight,
		atMarker = atMarker,
	}
	place(entry, position, look)
	model:SetAttribute("NpcId", info.id)
	model.Parent = Folders.child("Npcs")
	CollectionService:AddTag(model, Tags.Npc)
	spawned[info.id] = entry
	makePrompt(entry)
	NpcBuilder.startIdle(model)
end

local function markerFor(npcId: string): Instance?
	for _, marker in CollectionService:GetTagged(Tags.NpcSpawn) do
		if marker:GetAttribute("NpcId") == npcId and positionOf(marker) then
			return marker
		end
	end
	return nil
end

-- A marker that shows up late moves its NPC from the fallback spot.
local function onMarkerAdded(marker: Instance)
	local npcId = marker:GetAttribute("NpcId")
	local entry = if typeof(npcId) == "string" then spawned[npcId] else nil
	local position = positionOf(marker)
	if entry and position and not entry.atMarker then
		entry.atMarker = true
		place(entry, position, lookOf(marker))
	end
end

local function spawnAll()
	local center = villageCenter()
	local fallbackIndex = 0
	for _, info in NpcData.list do
		if not spawned[info.id] then
			local marker = markerFor(info.id)
			local position = if marker then positionOf(marker) else nil
			if marker and position then
				spawnNpc(info, position, lookOf(marker), true)
			else
				fallbackIndex += 1
				local spot = Ground.ring(
					center,
					FALLBACK_RADIUS,
					fallbackIndex / #NpcData.list * math.pi * 2
				)
				spawnNpc(info, spot, center - spot, false)
			end
		end
	end
end

-- The NPC model by id (nil before it is spawned).
function NpcSystem.getNpc(npcId: string): Model?
	local entry = spawned[npcId]
	return if entry then entry.model else nil
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function NpcSystem.init()
	showRemote = Net.event("Dialog.Show")
	chooseRemote = Net.event("Dialog.Choose")
	closeRemote = Net.event("Dialog.Close")
end

function NpcSystem.start()
	chooseRemote.OnServerEvent:Connect(onChoose)
	Players.PlayerRemoving:Connect(function(player: Player)
		sessions[player] = nil
		lastTalk[player] = nil
	end)

	-- Walking away (or dying) ends the talk.
	local timer = 0
	RunService.Heartbeat:Connect(function(dt: number)
		timer += dt
		if timer < 0.5 then
			return
		end
		timer = 0
		for player, session in sessions do
			if not closeEnough(player, session.npcId, WALK_AWAY) then
				endSession(player, true)
			end
		end
	end)

	World.waitUntilReady()
	task.wait(MARKER_WAIT)
	CollectionService:GetInstanceAddedSignal(Tags.NpcSpawn):Connect(onMarkerAdded)
	spawnAll()
end

return NpcSystem
