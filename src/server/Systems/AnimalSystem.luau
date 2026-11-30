--!strict
-- The Earth's animals: cute critters made of parts (tag Animal) that wander
-- near home, keep out of the water and hop around. Each one has Species
-- (a lowercase Portuguese word), Health, MaxHealth and Hurt. When Hurt
-- becomes true the animal stops, lies on its side and shows 💔; when it
-- goes back to false it stands up, shows 💖 and wanders again.
--
-- Movement runs on the server at ~10 Hz: each animal's root is unanchored,
-- owned by the server and pulled by AlignPosition/AlignOrientation toward
-- targets found with short raycasts toward the Earth's centre.
--
-- Also the Earth's test commands (Studio only): /bioma, /lugar, /ferir,
-- /curar_animais.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))
local Tags = require(Shared:WaitForChild("Tags"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local World = require(script.Parent:WaitForChild("World"))

local EarthFolder = script.Parent.Parent:WaitForChild("World"):WaitForChild("Earth")
local AnimalModels = require(EarthFolder:WaitForChild("AnimalModels"))
local Heightmap = require(EarthFolder:WaitForChild("Heightmap"))
local Layout = require(EarthFolder:WaitForChild("Layout"))
local Placement = require(EarthFolder:WaitForChild("Placement"))

local AnimalSystem = {}

local TICK = 0.1
local R = Layout.SEA_RADIUS
local TAU = 2 * math.pi
local random = Random.new(5005)

type Herd = {
	species: string,
	count: number,
	biomes: { string },
	around: Vector3?,
	radius: number?,
	minRadius: number?,
}

local HERDS: { Herd } = {
	{
		species = "coelho",
		count = 5,
		biomes = { "meadow", "forest", "village" },
		around = Layout.VILLAGE,
		radius = 150,
		minRadius = 35,
	},
	{ species = "coelho", count = 3, biomes = { "meadow", "valley" } },
	{
		species = "ovelha",
		count = 5,
		biomes = { "meadow", "village" },
		around = Layout.VILLAGE,
		radius = 175,
		minRadius = 70,
	},
	{
		species = "cervo",
		count = 3,
		biomes = { "forest" },
		around = Layout.PLACES.floresta,
		radius = 130,
	},
	{ species = "cervo", count = 2, biomes = { "forest" } },
	{ species = "raposa", count = 2, biomes = { "forest" } },
	{ species = "raposa", count = 2, biomes = { "snow" } },
	{
		species = "pinguim",
		count = 3,
		biomes = { "snow", "beach" },
		around = Layout.PLACES.polo_norte,
		radius = 160,
	},
	{
		species = "pinguim",
		count = 3,
		biomes = { "snow", "beach" },
		around = Layout.PLACES.polo_sul,
		radius = 160,
	},
	{
		species = "caranguejo",
		count = 3,
		biomes = { "beach" },
		around = Layout.PLACES.praia,
		radius = 110,
	},
	{ species = "caranguejo", count = 2, biomes = { "beach" } },
	{ species = "lagarto", count = 3, biomes = { "desert" } },
	{ species = "camelo", count = 3, biomes = { "desert" } },
}

type Animal = {
	model: Model,
	root: BasePart,
	species: AnimalModels.Species,
	align: AlignPosition,
	turn: AlignOrientation,
	label: BillboardGui,
	text: TextLabel,
	labelUntil: number,
	home: Vector3, -- unit direction from the Earth's centre
	homeCos: number, -- cosine of the roaming radius
	direction: Vector3, -- where it stands now
	ground: Vector3, -- the ground point under it
	heading: Vector3, -- unit tangent it walks along
	walking: boolean,
	hurt: boolean,
	timer: number,
	phase: number,
}

local animals: { Animal } = {}
local center = Vector3.zero
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.IgnoreWater = true

-- A CFrame at `position` with UpVector `up`, facing along `heading` (or 90
-- degrees from it, for animals that walk sideways).
local function frame(position: Vector3, up: Vector3, heading: Vector3, sideways: boolean?): CFrame
	local forward = heading - up * heading:Dot(up)
	if forward.Magnitude < 1e-4 then
		forward = up:Cross(if math.abs(up.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis)
	end
	forward = forward.Unit
	if sideways then
		forward = up:Cross(forward)
	end
	return CFrame.fromMatrix(position, up:Cross(-forward), up, -forward)
end

-- The ground a little above and below where the animal stands now.
local function groundNear(direction: Vector3, radius: number): RaycastResult?
	return Workspace:Raycast(center + direction * (radius + 8), -direction * 20, groundParams)
end

local function randomTangent(up: Vector3): Vector3
	local side = up:Cross(if math.abs(up.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	return CFrame.fromAxisAngle(up, random:NextNumber(0, TAU)):VectorToWorldSpace(side)
end

local function show(animal: Animal, text: string, untilTime: number)
	animal.text.Text = text
	animal.label.Enabled = true
	animal.labelUntil = untilTime
end

-- Moves the align targets to where the animal stands (and bounces).
local function place(animal: Animal)
	local species = animal.species
	local up = animal.direction
	local hop = 0
	if animal.walking then
		hop = math.abs(math.sin(animal.phase * math.pi * 2.2)) * species.hop
	end
	animal.align.Position = animal.ground + up * (species.size.Y / 2 + hop)
	animal.turn.CFrame = frame(Vector3.zero, up, animal.heading, species.sideways)
end

local function setHurt(animal: Animal, hurt: boolean)
	if animal.hurt == hurt then
		return
	end
	animal.hurt = hurt
	animal.walking = false
	local species = animal.species
	if hurt then
		-- Lie down on one side, where it is.
		local up = animal.direction
		animal.turn.CFrame = frame(Vector3.zero, up, animal.heading, species.sideways)
			* CFrame.Angles(0, 0, math.pi / 2)
		animal.align.Position = animal.ground + up * (species.size.X / 2)
		show(animal, "💔", math.huge)
	else
		animal.timer = 1.5
		show(animal, "💖", os.clock() + 2.5)
		place(animal)
	end
end

-- Whether the animal may step onto `direction`.
local function canStand(animal: Animal, direction: Vector3): boolean
	if
		direction:Dot(animal.home) < animal.homeCos
		and direction:Dot(animal.home) < animal.direction:Dot(animal.home)
	then
		return false -- too far from home
	end
	if Heightmap.isWet(direction) then
		if not animal.species.shore then
			return false
		end
		if Heightmap.waterLevelAt(direction) - Heightmap.heightAt(direction) > 1.2 then
			return false
		end
	end
	return Placement.isFree(direction, 0)
end

local function pickHeading(animal: Animal)
	local up = animal.direction
	if up:Dot(animal.home) < (1 + animal.homeCos) / 2 then
		-- Far out: head back toward home.
		local toward = animal.home - up * animal.home:Dot(up)
		if toward.Magnitude > 1e-6 then
			animal.heading = toward.Unit
			return
		end
	end
	animal.heading = randomTangent(up)
end

local function update(animal: Animal, dt: number, now: number)
	if animal.label.Enabled and now > animal.labelUntil then
		animal.label.Enabled = false
	end
	if animal.hurt then
		return
	end
	animal.timer -= dt
	if not animal.walking then
		-- Resting: the targets do not change until it sets off again.
		if animal.timer <= 0 then
			animal.walking = true
			animal.timer = random:NextNumber(2, 5)
			pickHeading(animal)
		end
		return
	end
	if animal.timer <= 0 then
		animal.walking = false
		animal.timer = random:NextNumber(1.5, 4)
		place(animal)
		return
	end

	local nextDirection =
		Placement.offset(animal.direction, animal.heading, animal.species.speed * dt)
	local hit = if canStand(animal, nextDirection)
		then groundNear(nextDirection, (animal.ground - center).Magnitude)
		else nil
	if hit and hit.Normal:Dot(nextDirection) > 0.6 then
		animal.direction = nextDirection
		animal.ground = hit.Position
		local tangent = animal.heading - nextDirection * animal.heading:Dot(nextDirection)
		if tangent.Magnitude > 1e-6 then
			animal.heading = tangent.Unit
		end
		animal.phase += dt
	else
		-- Water, a cliff, a path or too far from home: stop and think.
		animal.walking = false
		animal.timer = random:NextNumber(0.4, 1.2)
	end
	place(animal)
end

local function updateAll(dt: number, now: number)
	for index = #animals, 1, -1 do
		local animal = animals[index]
		if animal.model.Parent == nil then
			table.remove(animals, index)
		else
			update(animal, dt, now)
		end
	end
end

local function spawnAnimal(folder: Instance, speciesId: string, ground: Placement.Ground)
	local species = AnimalModels.SPECIES[speciesId]
	local up = ground.up
	local heading = randomTangent(up)
	local position = ground.position + up * (species.size.Y / 2)
	local model, root =
		AnimalModels.build(speciesId, frame(position, up, heading, species.sideways))
	model:SetAttribute("Species", speciesId)
	model:SetAttribute("MaxHealth", species.health)
	model:SetAttribute("Health", species.health)
	model:SetAttribute("Hurt", false)

	local attachment = Instance.new("Attachment")
	attachment.Name = "Align"
	attachment.Parent = root
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxForce = 1e6
	align.MaxVelocity = species.speed * 2 + 6
	align.Responsiveness = 30
	align.Position = position
	align.Parent = root
	local turn = Instance.new("AlignOrientation")
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = attachment
	turn.MaxTorque = 1e6
	turn.MaxAngularVelocity = 10
	turn.Responsiveness = 25
	turn.CFrame = root.CFrame.Rotation
	turn.Parent = root

	local label = Instance.new("BillboardGui")
	label.Name = "Mood"
	label.Size = UDim2.fromScale(2.2, 2.2)
	label.StudsOffset = Vector3.new(0, species.size.Y / 2 + 1.6, 0)
	label.LightInfluence = 0
	label.MaxDistance = 90
	label.Enabled = false
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Text = ""
	text.Parent = label
	label.Adornee = root
	label.Parent = root

	model.Parent = folder
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
		end
	end
	local owned, problem = pcall(function()
		root:SetNetworkOwner(nil)
	end)
	if not owned then
		warn(`[Animals] could not keep {speciesId} on the server: {problem}`)
	end

	local animal: Animal = {
		model = model,
		root = root,
		species = species,
		align = align,
		turn = turn,
		label = label,
		text = text,
		labelUntil = 0,
		home = up,
		homeCos = math.cos(species.roam / R),
		direction = up,
		ground = ground.position,
		heading = heading,
		walking = false,
		hurt = false,
		timer = random:NextNumber(0, 3),
		phase = 0,
	}
	table.insert(animals, animal)
	model:GetAttributeChangedSignal("Hurt"):Connect(function()
		setHurt(animal, model:GetAttribute("Hurt") == true)
	end)
	CollectionService:AddTag(model, Tags.Animal)
end

local function spawnAll(folder: Instance)
	for _, herd in HERDS do
		local biomes: { [string]: boolean } = {}
		for _, name in herd.biomes do
			biomes[name] = true
		end
		for _ = 1, herd.count do
			local ground = Placement.find(random, {
				count = 1,
				biomes = biomes,
				around = herd.around,
				radius = herd.radius,
				minRadius = herd.minRadius,
				maxSlope = 30,
				spacing = 3,
				margin = 2,
				tries = 80,
			})
			if ground then
				Placement.reserve(ground.position, 3)
				spawnAnimal(folder, herd.species, ground)
			end
		end
	end
	print(`[Animals] {#animals} animals wandering the Earth`)
end

-- Test commands ---------------------------------------------------------------

local function characterRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function nearestAnimal(position: Vector3, maxDistance: number): Model?
	local best: Model? = nil
	local bestDistance = maxDistance
	for _, tagged in CollectionService:GetTagged(Tags.Animal) do
		if tagged:IsA("Model") then
			local distance = (tagged:GetPivot().Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = tagged, distance
			end
		end
	end
	return best
end

local function registerCommands()
	DevSystem.register("bioma", "mostra o bioma onde você está", function(player: Player): string?
		local root = characterRoot(player)
		if not root then
			return "Sem personagem."
		end
		local direction = (root.Position - center).Unit
		local latitude, longitude = Surface.latLonFromDirection(direction)
		return string.format(
			"Bioma: %s (lat %.0f, lon %.0f)",
			World.biomeAt(direction),
			latitude,
			longitude
		)
	end)

	DevSystem.register(
		"lugar",
		"leva você a um lugar da Terra (/lugar vale)",
		function(player: Player, args: { string }): string?
			local names = {}
			for name in Layout.PLACES do
				table.insert(names, name)
			end
			table.sort(names)
			local target = Layout.PLACES[args[1] or ""]
			local root = characterRoot(player)
			local character = player.Character
			if not target then
				return "Lugares: " .. table.concat(names, ", ")
			end
			if not root or not character then
				return "Sem personagem."
			end
			local ground = Placement.ground(target)
			character:PivotTo(Surface.standingCFrame(ground.position + ground.up * 5, ground.up, 0))
			return `Bem-vindo: {args[1]}!`
		end
	)

	DevSystem.register("ferir", "machuca o animal mais perto", function(player: Player): string?
		local root = characterRoot(player)
		local animal = if root then nearestAnimal(root.Position, 80) else nil
		if not animal then
			return "Nenhum animal perto."
		end
		animal:SetAttribute("Health", 1)
		animal:SetAttribute("Hurt", true)
		return `{animal:GetAttribute("Species")} está machucado 💔`
	end)

	DevSystem.register("curar_animais", "cura todos os animais", function(): string?
		local healed = 0
		for _, tagged in CollectionService:GetTagged(Tags.Animal) do
			if tagged:GetAttribute("Hurt") == true then
				healed += 1
			end
			tagged:SetAttribute("Health", tagged:GetAttribute("MaxHealth"))
			tagged:SetAttribute("Hurt", false)
		end
		return `{healed} animais curados 💖`
	end)
end

function AnimalSystem.init()
	registerCommands()
end

function AnimalSystem.start()
	World.waitUntilReady()
	local context = World.getContext("earth")
	if not context then
		warn("[Animals] no Earth: no animals")
		return
	end
	center = context.center
	groundParams.FilterDescendantsInstances = { Workspace.Terrain }
	local folder = Instance.new("Folder")
	folder.Name = "Animais"
	folder.Parent = context.model
	spawnAll(folder)

	local last = os.clock()
	while true do
		task.wait(TICK)
		local now = os.clock()
		local ok, problem = pcall(updateAll, math.min(now - last, 0.5), now)
		if not ok then
			warn(`[Animals] {problem}`)
		end
		last = now
	end
end

return AnimalSystem
