--!strict
-- How the planet robots look on this client (server side: RobotSystem):
--   * a name tag "Robô-toupeira · nível 2" over each robot close by;
--   * parts on a "SpinMotor" (propellers, dishes, dust whirls) spin, and the
--     eye blinks while a robot winds up an attack (State = "windup");
--   * "Robot.Fx" draws the attack warnings (a line, a circle or a ring on
--     the ground) and the attacks themselves (beam, blob, shockwave, dust).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local Client = script.Parent.Parent
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Effects = require(Client:WaitForChild("Story"):WaitForChild("Effects"))
local GravityCamera = require(script.Parent:WaitForChild("GravityCamera"))

local TAG_DISTANCE = 55 -- name tags show this close
local SPIN_SPEED = 20 -- radians per second
local WARNING = Color3.fromRGB(255, 70, 110)
local MAX_DURATION = 3

type Tracked = {
	model: Model,
	tag: BillboardGui,
	motors: { Motor6D },
	eye: BasePart?,
	eyeColor: Color3?,
	angle: number,
}

local RobotController = {}

local tracked: { [Model]: Tracked } = {}

local function finite(vector: Vector3): boolean
	return vector.X == vector.X and vector.Magnitude < 1e7
end

local function makeTag(model: Model, body: BasePart): BillboardGui
	local name = model:GetAttribute("RobotName")
	local level = model:GetAttribute("RobotLevel")
	local gui = Instance.new("BillboardGui")
	gui.Name = "RobotTag"
	gui.Size = UDim2.fromOffset(200, 20)
	gui.StudsOffset = Vector3.new(0, body.Size.Y * 0.5 + 3.1, 0)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.Adornee = body
	gui.Enabled = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 240, 250)
	label.TextStrokeColor3 = Color3.fromRGB(70, 30, 90)
	label.TextStrokeTransparency = 0.1
	local nameText = if typeof(name) == "string" then name else "Robô"
	local levelText = if typeof(level) == "number" then tostring(level) else "?"
	label.Text = `{nameText} · nível {levelText}`
	label.Parent = gui
	gui.Parent = Effects.folder()
	return gui
end

local function untrack(model: Model)
	local entry = tracked[model]
	if entry then
		tracked[model] = nil
		entry.tag:Destroy()
	end
end

local function track(instance: Instance)
	if not instance:IsA("Model") or tracked[instance] then
		return
	end
	local model = instance
	if model:GetAttribute("EnemyId") ~= "robo" then
		return
	end
	local body = model.PrimaryPart or model:WaitForChild("Body", 5)
	if not body or not body:IsA("BasePart") or not model.Parent or tracked[model] then
		return
	end
	local motors: { Motor6D } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Name == "SpinMotor" then
			table.insert(motors, descendant)
		end
	end
	local eye = model:FindFirstChild("Eye")
	local eyePart = if eye and eye:IsA("BasePart") then eye else nil
	tracked[model] = {
		model = model,
		tag = makeTag(model, body),
		motors = motors,
		eye = eyePart,
		eyeColor = if eyePart then eyePart.Color else nil,
		angle = math.random() * math.pi * 2,
	}
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			untrack(model)
		end
	end)
end

----------------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------------

-- A flat disc lying on the ground (cylinders run along X).
local function disc(
	center: Vector3,
	up: Vector3,
	radius: number,
	color: Color3,
	lifetime: number
): Part
	local part = Instance.new("Part")
	part.Name = "RobotWarning"
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.new(0.15, radius * 2, radius * 2)
	local side = VectorMath.anyPerpendicular(up)
	part.CFrame = CFrame.fromMatrix(center + up * 0.15, up, side)
	part.Parent = Effects.folder()
	Debris:AddItem(part, lifetime)
	return part
end

-- A warning on the ground that fills up until the attack lands.
local function warnCircle(
	center: Vector3,
	up: Vector3,
	radius: number,
	duration: number,
	color: Color3,
	ring: boolean
)
	local edge = disc(center, up, radius, WARNING, duration)
	edge.Transparency = 0.55
	if ring then
		-- A shockwave: the middle stays clear, the edge glows.
		local inner = disc(center + up * 0.02, up, radius * 0.82, color, duration)
		inner.Transparency = 0.85
	end
	local fill = disc(center + up * 0.04, up, 0.2, color, duration)
	fill.Transparency = 0.35
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.15, radius * 2, radius * 2),
	}):Play()
end

local function warnLine(from: Vector3, to: Vector3, width: number, duration: number, color: Color3)
	local a = Effects.anchor(from, duration + 0.1)
	local b = Effects.anchor(to, duration + 0.1)
	local attachment0 = Instance.new("Attachment")
	attachment0.Parent = a
	local attachment1 = Instance.new("Attachment")
	attachment1.Parent = b
	local beam = Instance.new("Beam")
	beam.Attachment0 = attachment0
	beam.Attachment1 = attachment1
	beam.Color = ColorSequence.new(WARNING, color)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = width
	beam.Width1 = width
	beam.Transparency = NumberSequence.new(0.6)
	beam.Parent = a
	-- Blinks faster and faster until it fires.
	task.spawn(function()
		local started = os.clock()
		while beam.Parent and os.clock() - started < duration do
			local left = duration - (os.clock() - started)
			beam.Transparency =
				NumberSequence.new(if beam.Transparency.Keypoints[1].Value > 0.4 then 0.15 else 0.6)
			task.wait(math.clamp(left / 4, 0.05, 0.2))
		end
	end)
end

local function onFx(
	kind: unknown,
	position: unknown,
	other: unknown,
	size: unknown,
	duration: unknown,
	color: unknown
)
	if typeof(kind) ~= "string" or typeof(position) ~= "Vector3" or not finite(position) then
		return
	end
	local otherPoint = if typeof(other) == "Vector3" and finite(other) then other else nil
	local radius = if typeof(size) == "number" and size == size
		then math.clamp(size, 0.1, 40)
		else 1
	local seconds = if typeof(duration) == "number" and duration == duration
		then math.clamp(duration, 0.05, MAX_DURATION)
		else 0.5
	local tint = if typeof(color) == "Color3" then color else Color3.fromRGB(255, 120, 200)
	-- Ground effects send the "up" of the ground as `other`; lines send their end.
	local up = if otherPoint and otherPoint.Magnitude > 1e-3 then otherPoint.Unit else Vector3.yAxis
	local root = CharacterState.root
	local distance = if root then (root.Position - position).Magnitude else math.huge

	if kind == "aim" and otherPoint then
		warnLine(position, otherPoint, radius, seconds, tint)
	elseif kind == "beam" and otherPoint then
		Effects.beam(position, otherPoint, tint, radius, seconds)
		Effects.beam(position, otherPoint, Color3.new(1, 1, 1), radius * 0.4, seconds)
		Effects.burst(otherPoint, { color = tint, count = 8, speed = 6, light = 6 })
	elseif kind == "circle" then
		warnCircle(position, up, radius, seconds, tint, false)
	elseif kind == "ring" then
		warnCircle(position, up, radius, seconds, tint, true)
	elseif kind == "boom" then
		Effects.burst(position, {
			color = tint,
			count = 26,
			speed = radius * 2.5,
			size = 1.3,
			light = radius * 2,
		})
		if distance < radius * 4 then
			GravityCamera.shake(0.3, 0.3)
		end
	elseif kind == "wave" then
		local wave = disc(position, up, 0.5, tint, 0.5)
		wave.Transparency = 0.2
		TweenService
			:Create(wave, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.6, radius * 2.1, radius * 2.1),
				Transparency = 0.9,
			})
			:Play()
		if distance < radius * 3 then
			GravityCamera.shake(0.4, 0.35)
		end
	elseif kind == "dust" then
		Effects.burst(position, {
			color = Color3.fromRGB(190, 180, 200),
			count = math.floor(4 + radius * 2),
			speed = 4,
			size = math.clamp(radius * 0.6, 0.8, 3),
			lifetime = 0.9,
			texture = Effects.Textures.Smoke,
			light = 0,
		})
	end
end

function RobotController.start()
	local remote = Net.event("Robot.Fx")
	remote.OnClientEvent:Connect(onFx)
	Net.unreliable("Robot.Dust").OnClientEvent:Connect(onFx)

	CollectionService:GetInstanceAddedSignal(Tags.Enemy):Connect(function(instance: Instance)
		task.spawn(track, instance)
	end)
	CollectionService:GetInstanceRemovedSignal(Tags.Enemy):Connect(function(instance: Instance)
		if instance:IsA("Model") then
			untrack(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(Tags.Enemy) do
		task.spawn(track, instance)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		local root = CharacterState.root
		local now = os.clock()
		for model, entry in tracked do
			local body = model.PrimaryPart
			if body then
				entry.tag.Enabled = root ~= nil
					and (root.Position - body.Position).Magnitude <= TAG_DISTANCE
			end
			entry.angle = (entry.angle + dt * SPIN_SPEED) % (math.pi * 2)
			for _, motor in entry.motors do
				motor.Transform = CFrame.Angles(0, entry.angle, 0)
			end
			local eye = entry.eye
			local color = entry.eyeColor
			if eye and color then
				local winding = model:GetAttribute("State") == "windup"
				local pulse = if winding then math.abs(math.sin(now * 18)) else 0
				eye.Color = color:Lerp(Color3.new(1, 1, 1), pulse * 0.7)
			end
		end
	end)
end

return RobotController
