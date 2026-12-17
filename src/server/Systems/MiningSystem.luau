--!strict
-- Mining: the client aims ("Mine" button, hold to keep swinging) and sends
-- "Mining.Hit" with an OreNode model or a terrain point. The server checks
-- the reach and the tool's mining tier against the resource's tier, gives
-- the resource and tells the client where to show the "+1".
--
--   OreNode   attributes Resource, Amount (hits left), MaxAmount. At 0 the
--             node hides (attribute Depleted = true) and comes back full
--             after 90-180 s. Optional NoRespawn = true destroys it instead.
--   Terrain   with a tool of tier 1 or more: digs a small hole and gives a
--             resource by the voxel material (rock -> pedra, sand -> areia,
--             ...). Never inside the village. Under water you dig the ground
--             below it; holes fill with water (see Gameplay/GroundWater).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Tags = require(Shared:WaitForChild("Tags"))

local InventorySystem = require(script.Parent.InventorySystem)
local NotifySystem = require(script.Parent.NotifySystem)

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local GroundWater = require(Gameplay:WaitForChild("GroundWater"))
local PlayerCheck = require(Gameplay:WaitForChild("PlayerCheck"))
local Visibility = require(Gameplay:WaitForChild("Visibility"))

local REACH = 12 -- studs from the character to the node or point
local DISTANCE_SLACK = 3 -- extra studs the server allows for lag
local HIT_INTERVAL = 0.3 -- seconds between accepted hits (the client swings every 0.45)
local NODE_RESPAWN_MIN = 90 -- seconds
local NODE_RESPAWN_MAX = 180
local DEFAULT_AMOUNT = 5 -- hits for a node without an Amount attribute
local BONUS_TIER = 4 -- tools of this tier or better give 2 per hit
local VILLAGE_RADIUS = 70 -- no digging this close to the VillageCenter
local DIG_RADIUS = 3
local VOXEL = 4
local WARNING_COOLDOWN = 2.5 -- seconds before the same warning shows again

-- What digging each terrain material gives. Anything else (grass, leaves,
-- ...) only makes dust.
local TERRAIN_RESOURCES: { [Enum.Material]: string } = {
	[Enum.Material.Rock] = "pedra",
	[Enum.Material.Slate] = "pedra",
	[Enum.Material.Basalt] = "pedra",
	[Enum.Material.Granite] = "pedra",
	[Enum.Material.Pavement] = "pedra",
	[Enum.Material.Cobblestone] = "pedra",
	[Enum.Material.Sand] = "areia",
	[Enum.Material.Sandstone] = "areia",
	[Enum.Material.Mud] = "argila",
	[Enum.Material.Ground] = "argila",
	[Enum.Material.Snow] = "gelo",
	[Enum.Material.Glacier] = "gelo",
	[Enum.Material.Ice] = "gelo",
	[Enum.Material.Salt] = "sal",
	[Enum.Material.Limestone] = "calcario",
	[Enum.Material.CrackedLava] = "obsidiana",
}

local MiningSystem = {}

-- (player, resourceId, count) every time mining gives something.
MiningSystem.mined = Signal.new() :: Signal.Signal<Player, string, number>

local resultRemote: RemoteEvent? = nil
local canHit = Net.rateLimiter(5)
local lastHit: { [Player]: number } = {}
local lastWarning: { [Player]: { [string]: number } } = {}
local maxAmounts: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local depleted: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local toolNames: { [number]: string } = {}

-- Name of the first tool that mines this tier ("Picareta de bronze").
local function toolForTier(tier: number): string
	local cached = toolNames[tier]
	if cached then
		return cached
	end
	local best: GameData.Item? = nil
	local bestTier = math.huge
	for _, item in GameData.itemList do
		local mining = item.stats.mining
		if mining and mining >= tier and mining < bestTier then
			best = item
			bestTier = mining
		end
	end
	local name = if best then best.name else "uma ferramenta melhor"
	toolNames[tier] = name
	return name
end

local function resourceTier(id: string): number
	local resource = GameData.resources[id]
	return if resource then resource.tier else 0
end

local function warnPlayer(player: Player, key: string, text: string)
	local now = os.clock()
	local perPlayer = lastWarning[player]
	if not perPlayer then
		perPlayer = {}
		lastWarning[player] = perPlayer
	end
	if (perPlayer[key] or 0) > now then
		return
	end
	perPlayer[key] = now + WARNING_COOLDOWN
	NotifySystem.send(player, text, "warning")
end

local function give(player: Player, resourceId: string, count: number, position: Vector3)
	if not InventorySystem.add(player, resourceId, count) then
		return
	end
	MiningSystem.mined:Fire(player, resourceId, count)
	local remote = resultRemote
	if remote then
		remote:FireClient(player, position, resourceId, count)
	end
end

----------------------------------------------------------------------------
-- Ore nodes
----------------------------------------------------------------------------

local function maxAmountOf(node: Instance): number
	local max = node:GetAttribute("MaxAmount")
	if typeof(max) == "number" and PlayerCheck.isFinite(max) and max >= 1 then
		return math.floor(max)
	end
	return maxAmounts[node] or DEFAULT_AMOUNT
end

local function deplete(node: Instance)
	depleted[node] = true
	node:SetAttribute("Depleted", true)
	if node:GetAttribute("NoRespawn") == true then
		node:Destroy()
		return
	end
	Visibility.hide(node)
	task.delay(PlayerCheck.randomDelay(NODE_RESPAWN_MIN, NODE_RESPAWN_MAX), function()
		depleted[node] = nil
		if node.Parent == nil then
			Visibility.forget(node)
			return
		end
		Visibility.show(node)
		node:SetAttribute("Amount", maxAmountOf(node))
		node:SetAttribute("Depleted", false)
	end)
end

local function hitNode(player: Player, root: BasePart, node: Instance)
	if depleted[node] or node:GetAttribute("Depleted") == true then
		return
	end
	if PlayerCheck.distanceTo(root.Position, node) > REACH + DISTANCE_SLACK then
		return
	end
	local resourceId = node:GetAttribute("Resource")
	if typeof(resourceId) ~= "string" or not GameData.isThing(resourceId) then
		return
	end
	local toolTier = GameData.miningTier(InventorySystem.getEquipped(player))
	local tier = resourceTier(resourceId)
	if toolTier < tier then
		warnPlayer(player, "tool", `Você precisa de: {toolForTier(tier)}`)
		return
	end

	local amountValue = node:GetAttribute("Amount")
	local amount = if typeof(amountValue) == "number" and PlayerCheck.isFinite(amountValue)
		then math.floor(amountValue)
		else maxAmountOf(node)
	if not maxAmounts[node] then
		maxAmounts[node] = math.max(amount, 1)
	end
	if amount <= 0 then
		deplete(node)
		return
	end
	amount -= 1
	node:SetAttribute("Amount", amount)
	local position = PlayerCheck.positionOf(node) or root.Position
	give(player, resourceId, if toolTier >= BONUS_TIER then 2 else 1, position)
	if amount <= 0 then
		deplete(node)
	end
end

----------------------------------------------------------------------------
-- Terrain
----------------------------------------------------------------------------

-- The solid material with the most terrain around a point (nil: no solid
-- ground), and whether there is water there.
local function dominantMaterial(point: Vector3): (Enum.Material?, boolean)
	local corner = Vector3.new(
		math.floor(point.X / VOXEL + 0.5) * VOXEL - VOXEL,
		math.floor(point.Y / VOXEL + 0.5) * VOXEL - VOXEL,
		math.floor(point.Z / VOXEL + 0.5) * VOXEL - VOXEL
	)
	local region = Region3.new(corner, corner + Vector3.one * (VOXEL * 2))
	local ok, materials, occupancies = pcall(function()
		return Workspace.Terrain:ReadVoxels(region, VOXEL)
	end)
	if not ok or not materials or not occupancies then
		return nil, false
	end
	local water = false
	local totals: { [Enum.Material]: number } = {}
	local size: Vector3 = materials.Size
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				local material: Enum.Material = materials[x][y][z]
				local occupancy: number = occupancies[x][y][z]
				if material == Enum.Material.Water then
					water = water or occupancy > 0
				elseif material ~= Enum.Material.Air and occupancy > 0 then
					totals[material] = (totals[material] or 0) + occupancy
				end
			end
		end
	end
	local best: Enum.Material? = nil
	local bestAmount = 0
	for material, amount in totals do
		if amount > bestAmount then
			best = material
			bestAmount = amount
		end
	end
	return best, water
end

local function digTerrain(player: Player, root: BasePart, point: Vector3)
	if (point - root.Position).Magnitude > REACH + DISTANCE_SLACK then
		return
	end
	local toolTier = GameData.miningTier(InventorySystem.getEquipped(player))
	if toolTier < 1 then
		warnPlayer(player, "tool", `Você precisa de: {toolForTier(1)}`)
		return
	end
	if PlayerCheck.isNearTagged(point, Tags.VillageCenter, VILLAGE_RADIUS) then
		warnPlayer(player, "village", "Não dá para cavar dentro da vila! 🏡")
		return
	end
	local material, water = dominantMaterial(point)
	if not material then
		if water then
			warnPlayer(player, "water", "Aqui só tem água! Mire no chão. 💧")
		end
		return
	end
	local resourceId = TERRAIN_RESOURCES[material]
	if resourceId and toolTier < resourceTier(resourceId) then
		warnPlayer(player, "tool", `Você precisa de: {toolForTier(resourceTier(resourceId))}`)
		return
	end

	Workspace.Terrain:FillBall(point, DIG_RADIUS, Enum.Material.Air)
	GroundWater.afterDig(point, DIG_RADIUS)
	if resourceId then
		give(player, resourceId, if toolTier >= BONUS_TIER then 2 else 1, point)
	else
		-- Only dust: tell the client so it can puff some.
		local remote = resultRemote
		if remote then
			remote:FireClient(player, point, "", 0)
		end
	end
end

----------------------------------------------------------------------------
-- Remote
----------------------------------------------------------------------------

local function onHit(player: Player, target: unknown)
	if not canHit(player) then
		return
	end
	local now = os.clock()
	if now - (lastHit[player] or 0) < HIT_INTERVAL then
		return
	end
	local root = PlayerCheck.getRoot(player)
	if not root then
		return
	end
	if typeof(target) == "Instance" then
		local node = PlayerCheck.findTagged(target, Tags.OreNode)
		if node then
			lastHit[player] = now
			hitNode(player, root, node)
		end
	elseif PlayerCheck.isFiniteVector(target) then
		lastHit[player] = now
		digTerrain(player, root, target :: Vector3)
	end
end

function MiningSystem.init()
	resultRemote = Net.event("Mining.Result")
	Net.event("Mining.Hit").OnServerEvent:Connect(onHit)
	Players.PlayerRemoving:Connect(function(player)
		lastHit[player] = nil
		lastWarning[player] = nil
	end)
end

return MiningSystem
