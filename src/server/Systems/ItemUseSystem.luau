--!strict
-- The "Usar" button: uses the item in the hand ("ItemUse.Use", itemId; the
-- server checks it really is the equipped item).
--   fruta      eat: +15 health
--   bandagem   heals a hurt Animal within 8 studs (a feat toward Biologia),
--              or yourself (+30) when no animal needs it
--   muda       plants a sapling in front of you that grows into a tree
--   balde      +1 água when terrain water is within 6 studs
--   lanterna   switches a light on the character on and off
--   scanner    highlights ores nearby for 10 s (drawn by the client)
-- Weapons are used with "Atacar" (the combat system); other things just
-- say they will be useful later.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local Net = require(Shared:WaitForChild("Net"))
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local InventorySystem = require(script.Parent.InventorySystem)
local KnowledgeSystem = require(script.Parent.KnowledgeSystem)
local NotifySystem = require(script.Parent.NotifySystem)

local Gameplay = script.Parent.Parent:WaitForChild("Gameplay")
local Planting = require(Gameplay:WaitForChild("Planting"))
local PlayerCheck = require(Gameplay:WaitForChild("PlayerCheck"))

local FRUIT_HEAL = 15
local BANDAGE_HEAL = 30 -- when items.json has no stats.heal
local ANIMAL_RANGE = 8
local DISTANCE_SLACK = 3
local WATER_RANGE = 6
local VOXEL = 4
local PLANT_DISTANCE = 4 -- studs in front of the player
local PLANT_SPACING = 5 -- studs between planted trees
local PLANT_VILLAGE_RADIUS = 45 -- keep the village paths free
local MAX_TREES_PER_PLAYER = 25
local MAX_TREES = 150
local LANTERN_NAME = "LanternLight"

-- Seconds between two uses of the same item.
local COOLDOWNS: { [string]: number } = {
	fruta = 0.6,
	bandagem = 0.8,
	muda = 1,
	balde = 0.6,
	lanterna = 0.4,
	scanner = 4,
}
local DEFAULT_COOLDOWN = 1

-- "Você cuidou <do coelhinho>!" Portuguese needs the right article.
local ANIMAL_NAMES: { [string]: string } = {
	coelho = "do coelhinho",
	capivara = "da capivara",
	passaro = "do passarinho",
	raposa = "da raposinha",
	tartaruga = "da tartaruga",
	veado = "do veadinho",
	cervo = "do cervo",
	esquilo = "do esquilo",
	gato = "do gatinho",
	cachorro = "do cachorrinho",
	ovelha = "da ovelhinha",
	vaca = "da vaquinha",
	porco = "do porquinho",
	pato = "do patinho",
	galinha = "da galinha",
	urso = "do ursinho",
	panda = "do panda",
	pinguim = "do pinguim",
	foca = "da foquinha",
	sapo = "do sapinho",
	tucano = "do tucano",
	arara = "da arara",
	macaco = "do macaquinho",
	jabuti = "do jabuti",
	coruja = "da corujinha",
	borboleta = "da borboleta",
	cavalo = "do cavalinho",
	lobo = "do lobinho",
}

local ItemUseSystem = {}

local effectRemote: RemoteEvent? = nil
local canUse = Net.rateLimiter(4)
local lastUse: { [Player]: { [string]: number } } = {}
local plantedBy: { [Player]: number } = {}
local plantedTrees: { Model } = {}
local plantedFolder: Folder? = nil

local function effect(player: Player, kind: string, position: Vector3?)
	local remote = effectRemote
	if remote then
		remote:FireClient(player, kind, position)
	end
end

local function heal(player: Player, amount: number): boolean
	local humanoid = PlayerCheck.getHumanoid(player)
	if not humanoid or humanoid.Health >= humanoid.MaxHealth then
		return false
	end
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	return true
end

----------------------------------------------------------------------------
-- Each item
----------------------------------------------------------------------------

local function useFruit(player: Player, root: BasePart)
	if not heal(player, FRUIT_HEAL) then
		NotifySystem.send(player, "Você já está com a energia cheia! ⭐", "info")
		return
	end
	InventorySystem.remove(player, "fruta", 1)
	NotifySystem.send(player, `Que delícia! +{FRUIT_HEAL} de energia`, "good")
	effect(player, "heal", root.Position)
end

local function animalName(animal: Instance): string
	local custom = animal:GetAttribute("DisplayName")
	if typeof(custom) == "string" and custom ~= "" then
		return custom
	end
	local species = animal:GetAttribute("Species")
	if typeof(species) == "string" then
		return ANIMAL_NAMES[string.lower(species)] or `do {string.lower(species)}`
	end
	return "do bichinho"
end

local function findHurtAnimal(position: Vector3): Instance?
	local best: Instance? = nil
	local bestDistance = ANIMAL_RANGE + DISTANCE_SLACK
	for _, animal in CollectionService:GetTagged(Tags.Animal) do
		if animal:GetAttribute("Hurt") == true and animal:IsDescendantOf(Workspace) then
			local distance = PlayerCheck.distanceTo(position, animal)
			if distance <= bestDistance then
				best = animal
				bestDistance = distance
			end
		end
	end
	return best
end

local function useBandage(player: Player, root: BasePart)
	local animal = findHurtAnimal(root.Position)
	if animal then
		if not InventorySystem.remove(player, "bandagem", 1) then
			return
		end
		animal:SetAttribute("Hurt", false)
		local maxHealth = animal:GetAttribute("MaxHealth")
		if typeof(maxHealth) == "number" then
			animal:SetAttribute("Health", maxHealth)
		end
		NotifySystem.send(player, `Você cuidou {animalName(animal)}! 💖`, "good")
		effect(player, "heal", PlayerCheck.positionOf(animal))
		KnowledgeSystem.addFeat(player, "curar_animais", 1)
		return
	end
	local item = GameData.items.bandagem
	local amount: number = (if item then item.stats.heal else nil) or BANDAGE_HEAL
	if not heal(player, amount) then
		NotifySystem.send(
			player,
			"Você não está machucado. Guarde a bandagem para um animal ferido! 🐾",
			"info"
		)
		return
	end
	InventorySystem.remove(player, "bandagem", 1)
	NotifySystem.send(player, `Curativo feito! +{amount} de energia`, "good")
	effect(player, "heal", root.Position)
end

local function getPlantedFolder(): Folder
	local existing = plantedFolder
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlantedTrees"
	folder.Parent = Workspace
	plantedFolder = folder
	return folder
end

local plantParams = RaycastParams.new()
plantParams.FilterType = Enum.RaycastFilterType.Exclude
plantParams.IgnoreWater = false

local function bodyIdAt(position: Vector3): string?
	local body = Gravity.dominantBody(position)
	local id = if body then body:GetAttribute("BodyId") else nil
	return if typeof(id) == "string" then id else nil
end

local function usePlant(player: Player, root: BasePart)
	if bodyIdAt(root.Position) ~= "earth" then
		NotifySystem.send(player, "A muda só cresce na Terra! 🌍", "warning")
		return
	end
	if PlayerCheck.isNearTagged(root.Position, Tags.VillageCenter, PLANT_VILLAGE_RADIUS) then
		NotifySystem.send(
			player,
			"Plante longe da praça da vila, perto da floresta! 🌳",
			"warning"
		)
		return
	end
	-- Forget trees that were cut down or removed.
	for index = #plantedTrees, 1, -1 do
		if plantedTrees[index].Parent == nil then
			table.remove(plantedTrees, index)
		end
	end
	if (plantedBy[player] or 0) >= MAX_TREES_PER_PLAYER or #plantedTrees >= MAX_TREES then
		NotifySystem.send(
			player,
			"Você já plantou muitas árvores! Que floresta linda! 🌳",
			"info"
		)
		return
	end

	local up = Gravity.upAt(root.Position, root.CFrame.UpVector)
	local forward = VectorMath.tangent(root.CFrame.LookVector, up)
	local spot = root.Position + forward * PLANT_DISTANCE
	local spotUp = Gravity.upAt(spot, up)
	local ignore: { Instance } = { getPlantedFolder() }
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character then
			table.insert(ignore, character)
		end
	end
	local held = Workspace:FindFirstChild("HeldItems")
	if held then
		table.insert(ignore, held)
	end
	plantParams.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(spot + spotUp * 8, -spotUp * 30, plantParams)
	if not hit then
		NotifySystem.send(player, "Não achei chão para plantar aqui.", "warning")
		return
	end
	if hit.Material == Enum.Material.Water then
		NotifySystem.send(player, "Não dá para plantar na água! 💧", "warning")
		return
	end
	local onGround = hit.Instance:IsA("Terrain") or hit.Instance:FindFirstAncestor("Ground") ~= nil
	if not onGround then
		NotifySystem.send(player, "Plante direto na terra! 🌱", "warning")
		return
	end
	for _, tree in plantedTrees do
		if (tree:GetPivot().Position - hit.Position).Magnitude < PLANT_SPACING then
			NotifySystem.send(
				player,
				"Muito perto de outra árvore. Dê um espacinho! 🌱",
				"warning"
			)
			return
		end
	end
	if not InventorySystem.remove(player, "muda", 1) then
		return
	end

	local tree = Planting.plant(
		Surface.standingCFrame(hit.Position, spotUp, math.random() * math.pi * 2),
		getPlantedFolder(),
		function()
			if player.Parent then
				NotifySystem.send(player, "Sua árvore cresceu! 🌳", "good")
			end
		end
	)
	tree:SetAttribute("PlantedBy", player.UserId)
	table.insert(plantedTrees, tree)
	plantedBy[player] = (plantedBy[player] or 0) + 1
	NotifySystem.send(player, "Você plantou uma muda! Ela vai crescer. 🌱", "good")
	effect(player, "plant", hit.Position)
end

local function waterNear(position: Vector3, radius: number): boolean
	local region = Region3.new(position - Vector3.one * radius, position + Vector3.one * radius)
		:ExpandToGrid(VOXEL)
	local ok, materials, occupancies = pcall(function()
		return Workspace.Terrain:ReadVoxels(region, VOXEL)
	end)
	if not ok or not materials or not occupancies then
		return false
	end
	local size: Vector3 = materials.Size
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				if materials[x][y][z] == Enum.Material.Water and occupancies[x][y][z] > 0.2 then
					return true
				end
			end
		end
	end
	return false
end

local function useBucket(player: Player, root: BasePart)
	if not waterNear(root.Position, WATER_RANGE) then
		NotifySystem.send(player, "Chegue pertinho da água para encher o balde. 💧", "info")
		return
	end
	if InventorySystem.add(player, "agua", 1) then
		NotifySystem.send(player, "+1 Água 💧", "item")
		effect(player, "water", root.Position)
	end
end

local function setLantern(player: Player, on: boolean)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root then
		return
	end
	local existing = root:FindFirstChild(LANTERN_NAME)
	if not on then
		if existing then
			existing:Destroy()
		end
		return
	end
	if existing then
		return
	end
	local light = Instance.new("PointLight")
	light.Name = LANTERN_NAME
	light.Color = Color3.fromRGB(255, 238, 195)
	light.Brightness = 2.5
	light.Range = 30
	light.Shadows = true
	light.Parent = root
end

local function useLantern(player: Player, root: BasePart)
	local on = root:FindFirstChild(LANTERN_NAME) == nil
	setLantern(player, on)
	NotifySystem.send(player, if on then "Lanterna ligada! 🔦" else "Lanterna desligada.", "info")
end

local function useScanner(player: Player, root: BasePart)
	NotifySystem.send(player, "Procurando minerais... 📡", "info")
	effect(player, "scan", root.Position)
end

local HANDLERS: { [string]: (Player, BasePart) -> () } = {
	fruta = useFruit,
	bandagem = useBandage,
	muda = usePlant,
	balde = useBucket,
	lanterna = useLantern,
	scanner = useScanner,
}

local function useOther(player: Player, itemId: string)
	local item = GameData.items[itemId]
	local text: string
	if item and item.category == "arma" then
		text = "Para lutar, use o botão Atacar! ⚔️"
	elseif GameData.miningTier(itemId) > 0 then
		text = "Para minerar, use o botão Minerar! ⛏️"
	elseif item and item.category == "traje" then
		text = `{item.name}: vista para visitar outros mundos. Em breve! 🚀`
	else
		text = `{GameData.displayName(itemId)} vai ser útil mais tarde! ✨`
	end
	NotifySystem.send(player, text, "info")
end

----------------------------------------------------------------------------
-- Remote
----------------------------------------------------------------------------

local function onUse(player: Player, itemId: unknown)
	if not canUse(player) or not PlayerCheck.isId(itemId) then
		return
	end
	local id = itemId :: string
	-- Only the item really in the hand (the client may be a step behind).
	if InventorySystem.getEquipped(player) ~= id then
		return
	end
	local root = PlayerCheck.getRoot(player)
	if not root then
		return
	end
	local now = os.clock()
	local perPlayer = lastUse[player]
	if not perPlayer then
		perPlayer = {}
		lastUse[player] = perPlayer
	end
	if now < (perPlayer[id] or 0) then
		return
	end
	perPlayer[id] = now + (COOLDOWNS[id] or DEFAULT_COOLDOWN)

	local handler = HANDLERS[id]
	if handler then
		handler(player, root)
	else
		useOther(player, id)
	end
end

function ItemUseSystem.init()
	effectRemote = Net.event("ItemUse.Effect")
	Net.event("ItemUse.Use").OnServerEvent:Connect(onUse)
	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
		plantedBy[player] = nil
	end)
end

function ItemUseSystem.start()
	-- No lantern left in the backpack: switch the light off.
	InventorySystem.changed:Connect(function(player, id, newCount)
		if id == "lanterna" and newCount <= 0 then
			setLantern(player, false)
		end
	end)
end

return ItemUseSystem
