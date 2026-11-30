--!strict
-- Draws the story on this client from the attributes the server keeps on
-- Workspace.Story and on the robot (see Server/Systems/StorySystem):
--   * the wormhole opens in the sky, every camera turns to it and a
--     message says "O céu se abriu!";
--   * the Escavador Colossal comes down smoothly, lands with a shake and
--     its drill spins while it works, shaking the ground nearby;
--   * felled trees fall over instead of popping;
--   * the pollution haze near the robot (Story/Pollution).
-- Players who join in the middle see the current state right away.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))

local Client = script.Parent.Parent
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Notify = require(Client:WaitForChild("UI"):WaitForChild("Notify"))
local StoryLib = Client:WaitForChild("Story")
local Effects = require(StoryLib:WaitForChild("Effects"))
local Pollution = require(StoryLib:WaitForChild("Pollution"))
local Wormhole = require(StoryLib:WaitForChild("Wormhole"))
local GravityCamera = require(script.Parent:WaitForChild("GravityCamera"))

local ROBOT_NAME = "EscavadorColossal"
local RECENT = 5 -- seconds: events older than this are not replayed for late joiners
local LOOK_TIME = 4 -- seconds the camera looks at the wormhole
local DRILL_SPEED = 5 -- radians per second
local DRILL_SHAKE_RANGE = 110
local DRILL_SHAKE_GAP = 6
local LANDING_SHAKE_RANGE = 260
local TREE_FALL_TIME = 1.3

local StoryController = {}

local story: Instance? = nil
local robot: Model? = nil
local descending = false
local lastLanded = 0
local lastDefeated = 0
local nextDrillShake = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function distanceTo(point: Vector3): number
	local root = CharacterState.root
	return if root then (root.Position - point).Magnitude else math.huge
end

----------------------------------------------------------------------------
-- The wormhole
----------------------------------------------------------------------------

local function updateWormhole(folder: Instance, firstLook: boolean)
	local state = folder:GetAttribute("WormholeState")
	local since = numberAttribute(folder, "WormholeSince")
	local elapsed = math.max(now() - since, 0)
	if state == "open" then
		local cframe = folder:GetAttribute("WormholeCFrame")
		local radius = folder:GetAttribute("WormholeRadius")
		if typeof(cframe) ~= "CFrame" or typeof(radius) ~= "number" then
			return
		end
		local wasOpen = Wormhole.isOpen()
		Wormhole.open(cframe, radius, elapsed)
		if not wasOpen and elapsed < RECENT and not firstLook then
			GravityCamera.lookAt(cframe.Position, LOOK_TIME)
			Notify.show("O céu se abriu!", "warning")
		end
	else
		Wormhole.close(elapsed)
	end
end

----------------------------------------------------------------------------
-- The robot
----------------------------------------------------------------------------

local function onLanded(model: Model)
	local landedAt = numberAttribute(model, "LandedAt")
	if landedAt <= lastLanded or now() - landedAt > RECENT then
		lastLanded = math.max(lastLanded, landedAt)
		return
	end
	lastLanded = landedAt
	local position = model:GetPivot().Position
	local distance = distanceTo(position)
	if distance < LANDING_SHAKE_RANGE then
		GravityCamera.shake(math.clamp(1.3 - distance / LANDING_SHAKE_RANGE, 0.25, 1.1), 1.2)
	end
	Effects.burst(position, {
		color = Color3.fromRGB(170, 150, 120),
		count = 40,
		speed = 30,
		size = 6,
		lifetime = 2,
		texture = Effects.Textures.Smoke,
		light = 0,
	})
end

local function onDefeated(model: Model)
	local defeatedAt = numberAttribute(model, "DefeatedAt")
	if defeatedAt <= lastDefeated or now() - defeatedAt > RECENT then
		lastDefeated = math.max(lastDefeated, defeatedAt)
		return
	end
	lastDefeated = defeatedAt
	local body = model:FindFirstChild("Body")
	local position = if body and body:IsA("Model")
		then body:GetPivot().Position
		else model:GetPivot().Position
	if distanceTo(position) < 200 then
		GravityCamera.shake(0.9, 1)
	end
	Effects.burst(
		position,
		{ color = Color3.fromRGB(255, 200, 120), count = 60, speed = 30, size = 2, light = 30 }
	)
end

local function watchRobot(model: Model)
	robot = model
	descending = false
	lastLanded = numberAttribute(model, "LandedAt")
	lastDefeated = numberAttribute(model, "DefeatedAt")
	-- Already landed or defeated long ago: nothing to replay. A fresh event
	-- (within RECENT seconds) still plays.
	if now() - lastLanded < RECENT then
		lastLanded = 0
	end
	if now() - lastDefeated < RECENT then
		lastDefeated = 0
	end
	model:GetAttributeChangedSignal("LandedAt"):Connect(function()
		onLanded(model)
	end)
	model:GetAttributeChangedSignal("DefeatedAt"):Connect(function()
		onDefeated(model)
	end)
	onLanded(model)
	onDefeated(model)
end

local function updateRobot(dt: number)
	local model = robot
	if not model or not model.Parent then
		robot = nil
		return
	end

	-- Coming down from the wormhole.
	local start = numberAttribute(model, "DescentStart")
	local duration = numberAttribute(model, "DescentDuration")
	local from = model:GetAttribute("DescentFrom")
	local to = model:GetAttribute("DescentTo")
	if start > 0 and duration > 0 and typeof(from) == "CFrame" and typeof(to) == "CFrame" then
		local alpha = (now() - start) / duration
		if alpha < 1 then
			local eased = 1 - (1 - math.max(alpha, 0)) ^ 3
			model:PivotTo(from:Lerp(to, eased))
			descending = true
		elseif descending then
			descending = false
			model:PivotTo(to)
		end
	elseif descending then
		descending = false
	end

	-- Drilling.
	if model:GetAttribute("DrillSpinning") == true then
		local drill = model:FindFirstChild("Drill")
		if drill and drill:IsA("Model") and drill.PrimaryPart then
			drill:PivotTo(drill:GetPivot() * CFrame.Angles(0, DRILL_SPEED * dt, 0))
		end
		local clock = os.clock()
		if clock >= nextDrillShake then
			nextDrillShake = clock + DRILL_SHAKE_GAP * (0.8 + math.random() * 0.4)
			local distance = distanceTo(model:GetPivot().Position)
			if distance < DRILL_SHAKE_RANGE then
				GravityCamera.shake(0.12 + 0.25 * (1 - distance / DRILL_SHAKE_RANGE), 0.7)
			end
		end
	end
end

----------------------------------------------------------------------------
-- Falling trees
----------------------------------------------------------------------------

local function animateFall(tree: Instance)
	if not tree:IsA("PVInstance") then
		return
	end
	local fellFrom = tree:GetAttribute("FellFrom")
	local felledAt = numberAttribute(tree, "FelledAt")
	if typeof(fellFrom) ~= "CFrame" or now() - felledAt > 2 then
		return
	end
	-- Wait until the fallen position has arrived from the server.
	local target = tree:GetPivot()
	for _ = 1, 20 do
		if
			(target.Position - fellFrom.Position).Magnitude > 0.05
			or target.Rotation ~= fellFrom.Rotation
		then
			break
		end
		task.wait()
		target = tree:GetPivot()
	end
	local started = os.clock()
	while tree.Parent and tree:GetAttribute("Felled") == true do
		local alpha = math.min((os.clock() - started) / TREE_FALL_TIME, 1)
		tree:PivotTo(fellFrom:Lerp(target, alpha * alpha))
		if alpha >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function StoryController.start()
	local folder = Workspace:WaitForChild("Story")
	story = folder

	for _, name in { "WormholeState", "WormholeCFrame", "WormholeSince" } do
		folder:GetAttributeChangedSignal(name):Connect(function()
			updateWormhole(folder, false)
		end)
	end
	updateWormhole(folder, true)

	local function onChild(child: Instance)
		if child.Name == ROBOT_NAME and child:IsA("Model") then
			watchRobot(child)
		end
	end
	folder.ChildAdded:Connect(onChild)
	for _, child in folder:GetChildren() do
		onChild(child)
	end

	CollectionService:GetInstanceAddedSignal(Tags.OreNode):Connect(function(instance: Instance)
		if instance:GetAttribute("FelledAt") ~= nil then
			task.spawn(animateFall, instance)
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		Wormhole.update(dt)
		updateRobot(dt)
		local current = story
		if current then
			local site = current:GetAttribute("SitePosition")
			Pollution.update(
				dt,
				numberAttribute(current, "Pollution"),
				if typeof(site) == "Vector3" then site else nil,
				numberAttribute(current, "PollutionRadius")
			)
		end
	end)
end

return StoryController
