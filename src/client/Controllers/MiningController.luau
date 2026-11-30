--!strict
-- Mining on this screen: holding "Minerar" (Q, R1 or the touch button)
-- swings every 0.45 s at a target and asks the server ("Mining.Hit"):
--   1. the OreNode under the centre of the screen, within 14 studs;
--   2. else the nearest OreNode in front of the character (10 studs);
--   3. else the terrain under the centre of the screen;
--   4. else the ground right in front of the feet.
-- Effects: the swing animation, particles in the mineral's colour, a shake
-- of the rock and a floating "+1 Pedra" when the server confirms
-- ("Mining.Result"). With Geologia básica, ores nearby sparkle.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Notify = require(Client:WaitForChild("UI"):WaitForChild("Notify"))
local Gameplay = Client:WaitForChild("Gameplay")
local Effects = require(Gameplay:WaitForChild("Effects"))
local InventoryState = require(Gameplay:WaitForChild("InventoryState"))
local KnowledgeState = require(Gameplay:WaitForChild("KnowledgeState"))

local SWING_INTERVAL = 0.45
local AIM_RANGE = 14 -- studs from the character
local FALLBACK_RANGE = 10
local FEET_PROBE = 8
local DUST_COLOR = Color3.fromRGB(190, 170, 140)
local SPARKLE_SCIENCE = "geologia_basica"
local SPARKLE_RANGE = 40
local SPARKLE_MAX = 10
local SPARKLE_INTERVAL = 0.5

local MiningController = {}

local hitRemote: RemoteEvent? = nil
local swinging = false
local warnedThisPress = false
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function oreNodeOf(instance: Instance): Instance?
	local current: Instance? = instance
	for _ = 1, 6 do
		if not current or current == Workspace then
			return nil
		end
		if CollectionService:HasTag(current, Tags.OreNode) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function isAvailable(node: Instance): boolean
	return node:GetAttribute("Depleted") ~= true and node:IsDescendantOf(Workspace)
end

-- Distance from a point to a node's box, and the node's centre.
local function distanceTo(node: Instance, point: Vector3): (number, Vector3?)
	local cframe: CFrame
	local size: Vector3
	if node:IsA("Model") then
		cframe, size = node:GetBoundingBox()
	elseif node:IsA("BasePart") then
		cframe, size = node.CFrame, node.Size
	else
		return math.huge, nil
	end
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size / 2
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - clamped).Magnitude, cframe.Position
end

local function updateFilter()
	local ignore: { Instance } = {}
	local character = CharacterState.character
	if character then
		table.insert(ignore, character)
	end
	local held = Workspace:FindFirstChild("HeldItems")
	if held then
		table.insert(ignore, held)
	end
	rayParams.FilterDescendantsInstances = ignore
end

-- Returns an OreNode, or a terrain point, and where to show the effect.
local function pickTarget(root: BasePart): (Instance?, Vector3?, Vector3)
	updateFilter()
	local camera = Workspace.CurrentCamera
	local viewport = camera.ViewportSize
	local ray = camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
	local length = (camera.CFrame.Position - root.Position).Magnitude + AIM_RANGE
	local hit = Workspace:Raycast(ray.Origin, ray.Direction.Unit * length, rayParams)

	local terrainPoint: Vector3? = nil
	if hit and (hit.Position - root.Position).Magnitude <= AIM_RANGE then
		local node = oreNodeOf(hit.Instance)
		if node and isAvailable(node) then
			return node, nil, hit.Position
		end
		if hit.Instance:IsA("Terrain") and hit.Material ~= Enum.Material.Water then
			terrainPoint = hit.Position
		end
	end

	-- The nearest rock in front of the character (touch players rarely aim).
	local facing = CharacterState.facing
	local best: Instance? = nil
	local bestCenter: Vector3? = nil
	local bestDistance = FALLBACK_RANGE
	for _, node in CollectionService:GetTagged(Tags.OreNode) do
		if isAvailable(node) then
			local distance, center = distanceTo(node, root.Position)
			if center and distance <= bestDistance then
				local offset = center - root.Position
				if distance < 2 or offset.Magnitude < 1e-3 or offset.Unit:Dot(facing) > 0 then
					best = node
					bestCenter = center
					bestDistance = distance
				end
			end
		end
	end
	if best and bestCenter then
		return best, nil, bestCenter
	end

	if terrainPoint then
		return nil, terrainPoint, terrainPoint
	end
	local up = CharacterState.up
	local feetHit = Workspace:Raycast(root.Position + facing * 3, -up * FEET_PROBE, rayParams)
	if feetHit and feetHit.Instance:IsA("Terrain") and feetHit.Material ~= Enum.Material.Water then
		return nil, feetHit.Position, feetHit.Position
	end
	return nil, nil, root.Position + facing * 3
end

local function swing()
	local root = CharacterState.root
	local remote = hitRemote
	if not root or not remote or ActionInput.isBlocked() then
		return
	end
	CharacterState.playAction("Slash", 1.3)
	local node, point, effectPosition = pickTarget(root)
	if node then
		remote:FireServer(node)
		Effects.shake(node)
		local resourceId = node:GetAttribute("Resource")
		local color = if typeof(resourceId) == "string"
			then GameData.colorOf(resourceId)
			else DUST_COLOR
		Effects.burst(effectPosition, color, 12, CharacterState.up)
	elseif point then
		if GameData.miningTier(InventoryState.getEquipped()) < 1 then
			-- Bare hands cannot dig: say it once per press, not every swing.
			if not warnedThisPress then
				warnedThisPress = true
				Notify.show("Para cavar o chão, segure uma picareta! ⛏️", "warning")
			end
			return
		end
		remote:FireServer(point)
		Effects.burst(point, DUST_COLOR, 10, CharacterState.up)
	end
end

local function onResult(position: unknown, resourceId: unknown, count: unknown)
	if typeof(position) ~= "Vector3" or typeof(resourceId) ~= "string" then
		return
	end
	local up = CharacterState.up
	if resourceId == "" then
		Effects.burst(position, DUST_COLOR, 16, up)
		return
	end
	local amount = if typeof(count) == "number" then count else 1
	local color = GameData.colorOf(resourceId)
	Effects.burst(position, color, 18, up)
	Effects.floatingText(
		position,
		`+{amount} {GameData.displayName(resourceId)}`,
		color:Lerp(Color3.new(1, 1, 1), 0.4),
		up
	)
end

----------------------------------------------------------------------------
-- Geologia básica: ores nearby sparkle
----------------------------------------------------------------------------

local sparkles: { [Instance]: ParticleEmitter } = {}

local function hostPart(node: Instance): BasePart?
	if node:IsA("BasePart") then
		return node
	end
	if node:IsA("Model") and node.PrimaryPart then
		return node.PrimaryPart
	end
	return node:FindFirstChildWhichIsA("BasePart", true)
end

local function addSparkle(node: Instance)
	local part = hostPart(node)
	if not part then
		return
	end
	local resourceId = node:GetAttribute("Resource")
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "GeologySparkle"
	emitter.Rate = 3
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(
		if typeof(resourceId) == "string" then GameData.colorOf(resourceId) else Color3.new(1, 1, 1)
	)
	emitter.Parent = part
	sparkles[node] = emitter
end

local function updateSparkles()
	local root = CharacterState.root
	local wanted: { [Instance]: boolean } = {}
	if root and KnowledgeState.knows(SPARKLE_SCIENCE) then
		local candidates = {}
		for _, node in CollectionService:GetTagged(Tags.OreNode) do
			if isAvailable(node) then
				local pivot = if node:IsA("Model")
					then node:GetPivot().Position
					elseif node:IsA("BasePart") then node.Position
					else nil
				if pivot then
					local distance = (pivot - root.Position).Magnitude
					if distance <= SPARKLE_RANGE then
						table.insert(candidates, { node = node, distance = distance })
					end
				end
			end
		end
		table.sort(candidates, function(a, b)
			return a.distance < b.distance
		end)
		for index = 1, math.min(#candidates, SPARKLE_MAX) do
			wanted[candidates[index].node] = true
		end
	end
	for node, emitter in sparkles do
		if not wanted[node] then
			emitter:Destroy()
			sparkles[node] = nil
		end
	end
	for node in wanted do
		if not sparkles[node] then
			addSparkle(node)
		end
	end
end

function MiningController.start()
	InventoryState.start()
	KnowledgeState.start()
	hitRemote = Net.event("Mining.Hit")
	Net.event("Mining.Result").OnClientEvent:Connect(onResult)

	ActionInput.onBegan("Mine", function()
		warnedThisPress = false
		if swinging then
			return
		end
		swinging = true
		task.spawn(function()
			while ActionInput.isDown("Mine") do
				swing()
				task.wait(SWING_INTERVAL)
			end
			swinging = false
		end)
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= SPARKLE_INTERVAL then
			elapsed = 0
			updateSparkles()
		end
	end)
end

return MiningController
