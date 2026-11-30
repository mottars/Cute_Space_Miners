--!strict
-- The sky of the whole Solar System, drawn on this screen only:
--   * copies of far bodies in their true direction and size (Sky/Impostors),
--     with the name of the one you look straight at;
--   * a dome with twinkling stars (Sky/StarField): the blue sky of the
--     Earth's day, the black of space, tinted air on Venus, Mars and Titan;
--   * small animations of the bodies (Sky/SkyAnimator);
--   * a Lighting.Sky without the default moon (the real Moon is in the sky).
-- Public: SkyController.getSpaceFactor() -> number, 0 on the Earth in
-- daylight, 1 in space or at night (other systems may fade the Atmosphere
-- with it).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))
local Sky = script.Parent.Parent:WaitForChild("Sky")
local Impostors = require(Sky:WaitForChild("Impostors"))
local SkyAnimator = require(Sky:WaitForChild("SkyAnimator"))
local StarField = require(Sky:WaitForChild("StarField"))

local SkyController = {}

local MAX_REACH = 12000
local BUILT_TIMEOUT = 90
-- Worlds with air you can stand in (the giants are not walkable).
local AIR: { [string]: boolean } = { venus = true, mars = true, titan = true }

type Body = { id: string, model: Model, center: Vector3, radius: number, tint: Color3? }

local bodies: { Body } = {}
local spaceFactor = 1
local container: Folder? = nil
local ignore: { Instance } = {}

function SkyController.getSpaceFactor(): number
	return spaceFactor
end

local function setUpLightingSky()
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		local created = Instance.new("Sky")
		created.Name = "SpaceSky"
		created.Parent = Lighting
		sky = created
	end
	if sky then
		sky.CelestialBodiesShown = true
		sky.MoonAngularSize = 0
		sky.SunAngularSize = 8
		sky.StarCount = 0
	end
end

local function addBody(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local data = GameData.bodies[model.Name]
	if not data then
		return
	end
	local center = model.PrimaryPart or model:WaitForChild("GravityCenter", 30)
	if not (center and center:IsA("BasePart")) then
		return
	end
	if model.Name ~= "earth" and model:GetAttribute("Built") ~= true then
		local started = os.clock()
		while model:GetAttribute("Built") ~= true and os.clock() - started < BUILT_TIMEOUT do
			task.wait(0.5)
		end
	end
	table.insert(bodies, {
		id = model.Name,
		model = model,
		center = center.Position,
		radius = data.radius,
		tint = if AIR[model.Name] then GameData.bodyColor(model.Name, "atmosphere") else nil,
	})
	Impostors.add(model)
end

local function visualRadius(body: Body): number
	local value = body.model:GetAttribute("VisualRadius")
	return if typeof(value) == "number" then value else body.radius
end

local function update()
	local camera = Workspace.CurrentCamera
	local parent = container
	if not camera or not parent then
		return
	end
	if parent.Parent ~= camera then
		parent.Parent = camera
	end
	local cameraCFrame = camera.CFrame
	local position = cameraCFrame.Position

	-- Where are we? The nearest surface decides the look of the sky.
	local nearest: Body? = nil
	local nearestHeight = math.huge
	local reach = Impostors.maxReach()
	for _, body in bodies do
		local distance = (body.center - position).Magnitude
		local height = distance - body.radius
		if height < nearestHeight then
			nearest = body
			nearestHeight = height
		end
		local visual = visualRadius(body)
		if distance < visual + Impostors.SHOW_REAL then
			reach = math.max(reach, distance + visual)
		end
	end

	local space = 1
	local tint = Color3.new(0, 0, 0)
	local tintAmount = 0
	if nearest then
		local up = (position - nearest.center).Unit
		local day = math.clamp((up:Dot(Lighting:GetSunDirection()) + 0.1) / 0.25, 0, 1)
		local low = 1 - math.clamp((nearestHeight - 150) / 1200, 0, 1)
		if nearest.id == "earth" then
			space = 1 - day * low
		elseif nearest.tint then
			tint = nearest.tint :: Color3
			tintAmount = low * (0.3 + 0.5 * day)
		end
	end
	spaceFactor = space

	Impostors.update(cameraCFrame, ignore)
	StarField.update(position, space, math.min(reach, MAX_REACH), tint, tintAmount)
	SkyAnimator.update(position, os.clock())
end

local function trackCharacter(character: Model?)
	local parent = container
	table.clear(ignore)
	if parent then
		table.insert(ignore, parent)
	end
	if character then
		table.insert(ignore, character)
	end
end

function SkyController.start()
	setUpLightingSky()
	local folder = Instance.new("Folder")
	folder.Name = "Sky"
	folder.Parent = Workspace.CurrentCamera
	container = folder
	Impostors.init(folder)
	StarField.init(folder)

	local player = Players.LocalPlayer
	trackCharacter(player.Character)
	player.CharacterAdded:Connect(trackCharacter)

	RunService:BindToRenderStep("SkyUpdate", Enum.RenderPriority.Camera.Value + 10, update)

	local solar = Workspace:WaitForChild("SolarSystem")
	SkyAnimator.watch(solar)
	for _, child in solar:GetChildren() do
		task.spawn(addBody, child)
	end
	solar.ChildAdded:Connect(function(child)
		task.spawn(addBody, child)
	end)
end

return SkyController
