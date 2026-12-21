--!strict
-- Building things from the recipes in Data/items.json. A recipe has a
-- station ("mao" = by hand, anywhere; otherwise a Station of that kind
-- within 12 studs), ingredients and required sciences. The client only asks
-- ("Crafting.Craft", itemId); the server checks everything again.
--
-- Stations (category "estacao") are not put in the backpack: they are
-- placed on the ground in front of the player (tag Station, attributes
-- StationId and OwnerUserId), one of each kind per player; building one
-- again moves it. Every Station gets a "Usar" prompt that opens the
-- crafting menu ("Crafting.Open", stationId).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local InventorySystem = require(script.Parent.InventorySystem)
local KnowledgeSystem = require(script.Parent.KnowledgeSystem)
local NotifySystem = require(script.Parent.NotifySystem)
local World = require(script.Parent.World)

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local PlayerCheck = require(Gameplay:WaitForChild("PlayerCheck"))
local SaveData = require(Gameplay:WaitForChild("SaveData"))
local Prompts = require(Gameplay:WaitForChild("Prompts"))
local StationModels = require(Gameplay:WaitForChild("StationModels"))
local Stations = require(Gameplay:WaitForChild("Stations"))

local DISTANCE_SLACK = 4 -- extra studs the server allows for lag
local PROMPT_DISTANCE = 10
local PLACE_DISTANCE = 7 -- studs in front of the player
local PLACE_PROBE_UP = 15 -- the ground ray starts this high above the spot
local PLACE_PROBE_LOW = 3 -- ...or first this high, under the house's ceiling
local PLACE_PROBE_LENGTH = 45

local CraftingSystem = {}

-- (player, itemId, count) every time something is built.
CraftingSystem.crafted = Signal.new() :: Signal.Signal<Player, string, number>

local openRemote: RemoteEvent? = nil
local stationsFolder: Folder? = nil
-- Placed stations by owner: stations[userId][stationId] = model.
local placed: { [number]: { [string]: Model } } = {}
local canCraft = Net.rateLimiter(4)
local canUseStation = Net.rateLimiter(3)

local function getStationsFolder(): Folder
	local existing = stationsFolder
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "Stations"
	folder.Parent = Workspace
	stationsFolder = folder
	return folder
end

----------------------------------------------------------------------------
-- Placing stations on a round world
----------------------------------------------------------------------------

local placeParams = RaycastParams.new()
placeParams.FilterType = Enum.RaycastFilterType.Exclude
placeParams.IgnoreWater = false

-- Where a station goes: on the ground a few studs in front of the player,
-- standing along the local "up" and facing the player.
local function placementFor(root: BasePart): CFrame
	local up = Gravity.upAt(root.Position, root.CFrame.UpVector)
	local forward = VectorMath.tangent(root.CFrame.LookVector, up)
	local spot = root.Position + forward * PLACE_DISTANCE
	local spotUp = Gravity.upAt(spot, up)

	local ignore: { Instance } = { getStationsFolder() }
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			table.insert(ignore, character)
		end
	end
	local held = Workspace:FindFirstChild("HeldItems")
	if held then
		table.insert(ignore, held)
	end
	placeParams.FilterDescendantsInstances = ignore

	-- Not through a wall: stop a little before it.
	local wall = Workspace:Raycast(root.Position, forward * PLACE_DISTANCE, placeParams)
	if wall then
		spot = root.Position + forward * math.max(wall.Distance - 2.5, 0)
		spotUp = Gravity.upAt(spot, up)
	end

	-- First from just above the player's head, so inside the house the ray
	-- finds the floor and not the roof; on a steep hill (spot inside the
	-- slope) try again from high up.
	local hit = Workspace:Raycast(
		spot + spotUp * PLACE_PROBE_LOW,
		-spotUp * (PLACE_PROBE_LENGTH - PLACE_PROBE_UP + PLACE_PROBE_LOW),
		placeParams
	)
	if not hit then
		hit = Workspace:Raycast(
			spot + spotUp * PLACE_PROBE_UP,
			-spotUp * PLACE_PROBE_LENGTH,
			placeParams
		)
	end
	-- No ground below (a cliff, or space): put it at the player's feet.
	local ground = if hit then hit.Position else root.Position - up * 3

	local standing = Surface.standingCFrame(ground, spotUp)
	local toPlayer = VectorMath.tangent(root.Position - ground, spotUp)
	local look = standing.LookVector
	local spin = math.atan2(look:Cross(toPlayer):Dot(spotUp.Unit), look:Dot(toPlayer))
	return Surface.standingCFrame(ground, spotUp, spin)
end

-- Workstations are built inside the players' house (a Home marker).
local function isInsideHome(position: Vector3): boolean
	for _, home in CollectionService:GetTagged(Tags.Home) do
		local radius = home:GetAttribute("Radius")
		if
			home:IsA("BasePart")
			and typeof(radius) == "number"
			and (home.Position - position).Magnitude <= radius
		then
			return true
		end
	end
	return false
end

local function buildStation(player: Player, item: GameData.Item, cframe: CFrame)
	local byOwner = placed[player.UserId]
	if not byOwner then
		byOwner = {}
		placed[player.UserId] = byOwner
	end
	local model = StationModels.build(item.id, `{item.name} de {player.DisplayName}`)
	model.Name = `{item.id}_{player.UserId}`
	model:SetAttribute("StationId", item.id)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:PivotTo(cframe)
	model.Parent = getStationsFolder()
	-- Tagged last, so the attributes are there when the prompt is added.
	CollectionService:AddTag(model, Tags.Station)
	byOwner[item.id] = model
end

local function placeStation(player: Player, root: BasePart, item: GameData.Item)
	local cframe = placementFor(root)
	local byOwner = placed[player.UserId]
	local existing = if byOwner then byOwner[item.id] else nil
	if existing and existing.Parent then
		existing:PivotTo(cframe)
		NotifySystem.send(player, `Você mudou {item.name} de lugar.`, "info")
		return
	end
	buildStation(player, item, cframe)
end

local function removeStations(userId: number)
	local byOwner = placed[userId]
	placed[userId] = nil
	if byOwner then
		for _, model in byOwner do
			model:Destroy()
		end
	end
end

----------------------------------------------------------------------------
-- Saving (SaveSystem): where each of the player's workstations stands
----------------------------------------------------------------------------

local MAX_STATION_DISTANCE = 30000 -- studs from the origin (terrain limit)

export type SavedStation = { id: string, cframe: { number } }

function CraftingSystem.exportSave(player: Player): { SavedStation }
	local list: { SavedStation } = {}
	local byOwner = placed[player.UserId]
	if byOwner then
		for id, model in byOwner do
			if model.Parent then
				table.insert(list, { id = id, cframe = SaveData.fromCFrame(model:GetPivot()) })
			end
		end
	end
	table.sort(list, function(a: SavedStation, b: SavedStation): boolean
		return a.id < b.id
	end)
	return list
end

-- Builds the saved workstations again where they stood. Call once the world
-- is built.
function CraftingSystem.importSave(player: Player, data: unknown)
	removeStations(player.UserId)
	if typeof(data) ~= "table" or player.Parent == nil then
		return
	end
	for _, entry in data :: { any } do
		if typeof(entry) ~= "table" or typeof(entry.id) ~= "string" then
			continue
		end
		local item = GameData.items[entry.id]
		local cframe = SaveData.toCFrame(entry.cframe, MAX_STATION_DISTANCE)
		local byOwner = placed[player.UserId]
		if
			item
			and item.category == "estacao"
			and cframe
			and not (byOwner and byOwner[item.id])
		then
			buildStation(player, item, cframe)
		end
	end
end

----------------------------------------------------------------------------
-- Crafting
----------------------------------------------------------------------------

local function stationName(stationId: string): string
	local item = GameData.items[stationId]
	return if item then item.name else stationId
end

local function onCraft(player: Player, itemId: unknown)
	if not canCraft(player) or not PlayerCheck.isId(itemId) then
		return
	end
	local item = GameData.items[itemId :: string]
	if not item then
		return
	end
	local root = PlayerCheck.getRoot(player)
	if not root then
		return
	end

	local missingScience = {}
	for _, scienceId in item.requires do
		if not KnowledgeSystem.knows(player, scienceId) then
			table.insert(missingScience, GameData.displayName(scienceId))
		end
	end
	if #missingScience > 0 then
		NotifySystem.send(player, `Aprenda antes: {table.concat(missingScience, ", ")}.`, "warning")
		return
	end

	if
		item.station ~= "mao"
		and not Stations.findNear(item.station, root.Position, Stations.RANGE + DISTANCE_SLACK)
	then
		NotifySystem.send(player, `Chegue perto de: {stationName(item.station)}.`, "warning")
		return
	end

	if item.category == "estacao" and not isInsideHome(root.Position) then
		NotifySystem.send(
			player,
			`Construa {item.name} dentro da Sua Casa, na vila. 🏠`,
			"warning"
		)
		return
	end

	if not InventorySystem.removeMany(player, item.ingredients) then
		local missing = {}
		for id, need in item.ingredients do
			local lacking = need - InventorySystem.count(player, id)
			if lacking > 0 then
				table.insert(missing, `{lacking} {GameData.displayName(id)}`)
			end
		end
		table.sort(missing)
		NotifySystem.send(player, `Falta: {table.concat(missing, ", ")}.`, "warning")
		return
	end

	if item.category == "estacao" then
		placeStation(player, root, item)
	elseif not InventorySystem.add(player, item.id, 1) then
		-- The backpack is full of this item: give the ingredients back.
		for id, need in item.ingredients do
			InventorySystem.add(player, id, need)
		end
		NotifySystem.send(player, `Você não consegue carregar mais {item.name}.`, "warning")
		return
	end
	CraftingSystem.crafted:Fire(player, item.id, 1)
	NotifySystem.send(player, `Você construiu: {item.name}! 🔨`, "good")
end

----------------------------------------------------------------------------
-- The "Usar" prompt on every station
----------------------------------------------------------------------------

local function setupStation(station: Instance): (() -> ())?
	local host = Prompts.hostPart(station)
	if not host then
		return nil
	end
	local stationId = station:GetAttribute("StationId")
	local name = if typeof(stationId) == "string" then stationName(stationId) else "Estação"
	local prompt = Prompts.create(host, {
		actionText = "Usar",
		objectText = name,
		distance = PROMPT_DISTANCE,
		name = "StationPrompt",
	})
	local triggered = prompt.Triggered:Connect(function(player)
		local remote = openRemote
		local id = station:GetAttribute("StationId")
		if not remote or typeof(id) ~= "string" or not canUseStation(player) then
			return
		end
		local root = PlayerCheck.getRoot(player)
		if
			root
			and PlayerCheck.distanceTo(root.Position, station)
				<= Stations.RANGE + DISTANCE_SLACK
		then
			remote:FireClient(player, id)
		end
	end)
	return function()
		triggered:Disconnect()
		if prompt.Parent then
			prompt:Destroy()
		end
	end
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function CraftingSystem.init()
	openRemote = Net.event("Crafting.Open")
	Net.event("Crafting.Craft").OnServerEvent:Connect(onCraft)
	getStationsFolder()

	-- A player's stations go away with them (SaveSystem keeps where they
	-- stood). Deferred, so SaveSystem can still read them on its way out.
	Players.PlayerRemoving:Connect(function(player)
		local userId = player.UserId
		task.defer(function()
			local current = Players:GetPlayerByUserId(userId)
			if not current or current == player then
				removeStations(userId)
			end
		end)
	end)
end

function CraftingSystem.start()
	World.waitUntilReady()
	Prompts.watchTag(Tags.Station, setupStation)
end

return CraftingSystem
