--!strict
-- Builds the whole solar system when the server starts, then lets players
-- spawn (and respawn: CharacterAutoLoads stays off, see trySpawn).
--
-- This module is the conductor: it places one invisible gravity part per
-- celestial body (from Data/bodies.json and SolarLayout) and asks the
-- builders to dress them:
--   World/Earth   the Earth: terrain, biomes, village, animals
--   World/Bodies  the Sun, the other planets, moons, comet and mothership
-- Other systems wait for World.ready before using the world.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local SolarLayout = require(Shared:WaitForChild("SolarLayout"))
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))

local WorldFolder = script.Parent.Parent:WaitForChild("World")
local Types = require(WorldFolder:WaitForChild("Types"))
local Earth = require(WorldFolder:WaitForChild("Earth"))
local Bodies = require(WorldFolder:WaitForChild("Bodies"))

local World = {}

-- Fires once, when the world is built and players can spawn.
World.ready = Signal.new()

local isReady = false
local solarSystem: Folder? = nil
local contexts: { [string]: Types.BodyContext } = {}
local groundParams: { [string]: RaycastParams } = {}

-- Studio's default "Baseplate" template ships a baseplate and a spawn pad
-- that would sit inside the Earth. They are removed when the game runs
-- (the saved place file is not changed).
local function removeTemplateLeftovers()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			descendant:Destroy()
		end
	end
end

local function createBody(
	body: GameData.Body,
	center: Vector3,
	sunPosition: Vector3,
	parent: Instance
)
	local model = Instance.new("Model")
	model.Name = body.id

	local ground = Instance.new("Folder")
	ground.Name = "Ground"
	ground.Parent = model

	local decorations = Instance.new("Folder")
	decorations.Name = "Decorations"
	decorations.Parent = model

	-- The gravity source: a small invisible part at the centre. Its radius
	-- comes from the Radius attribute, not from its size.
	local gravityPart = Instance.new("Part")
	gravityPart.Name = "GravityCenter"
	gravityPart.Shape = Enum.PartType.Ball
	gravityPart.Size = Vector3.one
	gravityPart.Position = center
	gravityPart.Anchored = true
	gravityPart.CanCollide = false
	gravityPart.CanQuery = false
	gravityPart.CanTouch = false
	gravityPart.Transparency = 1
	gravityPart:SetAttribute("BodyId", body.id)
	gravityPart:SetAttribute("Radius", body.radius)
	gravityPart:SetAttribute("SurfaceGravity", body.gravity * Config.Gravity.OneG)
	gravityPart:SetAttribute("InfluenceRadius", body.influence * body.radius)
	gravityPart:SetAttribute("CoreRadiusFraction", body.core.k)
	gravityPart:SetAttribute("CoreDensityRatio", body.core.q)
	gravityPart.Parent = model
	model.PrimaryPart = gravityPart
	-- Tagged last, so the attributes are already there when Gravity sees it.
	CollectionService:AddTag(gravityPart, Gravity.TAG)

	model.Parent = parent

	contexts[body.id] = {
		id = body.id,
		data = body,
		model = model,
		center = center,
		radius = body.radius,
		gravityPart = gravityPart,
		sunPosition = sunPosition,
	}
end

----------------------------------------------------------------------------
-- Spawning
----------------------------------------------------------------------------

-- Characters wait (CharacterAutoLoads is off in default.project.json) until
-- the world exists, so nobody spawns into empty space, and until the
-- player's saved progress is in place (SaveSystem sets ProgressLoaded), so
-- nothing done before it arrives is lost. With autoload off, respawning
-- after a death is done here too.
local SAVE_GRACE = 20 -- seconds without SaveSystem starting before we give up on it

local serverStartedAt = os.clock()

local function waitsForSave(): boolean
	if Workspace:GetAttribute("SaveSystemActive") == true then
		return true
	end
	-- SaveSystem missing or broken: do not keep everyone in the void.
	return script.Parent:FindFirstChild("SaveSystem") ~= nil
		and os.clock() - serverStartedAt < SAVE_GRACE
end

local function trySpawn(player: Player)
	if
		isReady
		and player.Parent
		and not player.Character
		and (player:GetAttribute("ProgressLoaded") == true or not waitsForSave())
	then
		task.spawn(player.LoadCharacter, player)
	end
end

local function onCharacterAdded(player: Player, character: Model)
	local respawning = false
	local function respawnLater()
		if respawning then
			return
		end
		respawning = true
		task.wait(Players.RespawnTime)
		if player.Parent and (player.Character == character or player.Character == nil) then
			player:LoadCharacter()
		end
	end
	-- Removed without dying (destroyed, fell out of the world).
	character.AncestryChanged:Connect(function()
		if character.Parent == nil and player.Character == character then
			task.spawn(respawnLater)
		end
	end)
	local humanoid = character:WaitForChild("Humanoid", 30)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Died:Once(respawnLater)
	if humanoid.Health <= 0 then
		task.spawn(respawnLater)
	end
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal("ProgressLoaded"):Connect(function()
		trySpawn(player)
	end)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	trySpawn(player)
	-- In case SaveSystem never starts: try again once the grace is over.
	task.delay(SAVE_GRACE + 1, trySpawn, player)
end

local function letPlayersSpawn()
	for _, player in Players:GetPlayers() do
		trySpawn(player)
	end
end

function World.init()
	-- Planets provide gravity instead (see Gravity.luau).
	Workspace.Gravity = 0
	removeTemplateLeftovers()

	local folder = Instance.new("Folder")
	folder.Name = "SolarSystem"
	folder.Parent = Workspace
	solarSystem = folder
end

function World.start()
	local folder = solarSystem
	assert(folder, "World.init must run first")

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	-- LightingSystem.init has set the time of day by now, which decides the
	-- sun direction and so where every body sits.
	local positions = SolarLayout.compute(Lighting:GetSunDirection())
	local sunPosition = positions.sun or Vector3.zero
	for _, body in GameData.bodyList do
		createBody(body, positions[body.id] or Vector3.zero, sunPosition, folder)
	end

	local earth = contexts.earth
	assert(earth, "Data/bodies.json has no earth")
	local others = {}
	for _, body in GameData.bodyList do
		if body.id ~= "earth" then
			table.insert(others, contexts[body.id])
		end
	end

	-- The Earth first: players are waiting to spawn on it.
	local startedAt = os.clock()
	local ok, err = pcall(Earth.build, earth)
	if not ok then
		warn(`[World] Earth build failed: {err}`)
	end
	print(`[World] Earth built in {math.floor((os.clock() - startedAt) * 10) / 10}s`)

	startedAt = os.clock()
	ok, err = pcall(Bodies.buildAll, others)
	if not ok then
		warn(`[World] bodies build failed: {err}`)
	end
	print(`[World] other bodies built in {math.floor((os.clock() - startedAt) * 10) / 10}s`)

	isReady = true
	letPlayersSpawn()
	World.ready:Fire()
end

function World.isReady(): boolean
	return isReady
end

-- Blocks the calling thread until the world is built.
function World.waitUntilReady()
	if not isReady then
		World.ready:Wait()
	end
end

-- The invisible gravity part at a body's centre.
function World.getBody(bodyId: string): BasePart?
	local context = contexts[bodyId]
	return if context then context.gravityPart else nil
end

function World.getBodyModel(bodyId: string): Model?
	local context = contexts[bodyId]
	return if context then context.model else nil
end

function World.getContext(bodyId: string): Types.BodyContext?
	return contexts[bodyId]
end

-- Ground (terrain or a part in the body's Ground folder) seen straight down
-- from above the surface, in a direction from the body's centre.
function World.groundAt(bodyId: string, direction: Vector3): Vector3?
	local context = contexts[bodyId]
	if not context or direction.Magnitude < 1e-6 then
		return nil
	end
	local params = groundParams[bodyId]
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = {
			Workspace.Terrain,
			context.model:FindFirstChild("Ground") :: Instance,
		}
		params.IgnoreWater = true
		groundParams[bodyId] = params
	end
	local hit = Surface.groundAt(context.center, direction, context.radius * 2 + 50, params)
	return if hit then hit.Position else nil
end

-- Biome at a direction from the Earth's centre: "ocean", "beach",
-- "meadow", "forest", "desert", "mountain", "snow", "volcano", "valley" or
-- "village".
function World.biomeAt(direction: Vector3): string
	return Earth.biomeAt(direction)
end

return World
