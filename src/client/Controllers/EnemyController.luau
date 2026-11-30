--!strict
-- How enemies look on this client:
--   * drones spin their propeller and their eye glows brighter while they
--     charge a zap (State = "charge");
--   * every enemy (drones and the robot's power cores) gets a health bar
--     when hurt or close, and cores show when their shield is up;
--   * "Enemy.Fx" (kind, position, target?) draws explosions, zaps, the puff
--     of a new drone and a breaking core.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local Client = script.Parent.Parent
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Effects = require(Client:WaitForChild("Story"):WaitForChild("Effects"))
local GravityCamera = require(script.Parent:WaitForChild("GravityCamera"))

local BAR_DISTANCE = 45 -- bars show this close, or when the enemy is hurt
local PROPELLER_SPEED = 26 -- radians per second
local EYE_NORMAL = 1.5
local EYE_CHARGE = 7

type Tracked = {
	model: Model,
	bar: BillboardGui,
	fill: Frame,
	label: TextLabel,
	motor: Motor6D?,
	eye: BasePart?,
	eyeLight: PointLight?,
	eyeColor: Color3?,
	angle: number,
	connections: { RBXScriptConnection },
}

local EnemyController = {}

local tracked: { [Model]: Tracked } = {}

local function updateBar(entry: Tracked)
	local model = entry.model
	local health = model:GetAttribute("Health")
	local maxHealth = model:GetAttribute("MaxHealth")
	local current = if typeof(health) == "number" then health else 0
	local maximum = if typeof(maxHealth) == "number" and maxHealth > 0 then maxHealth else 1
	local fraction = math.clamp(current / maximum, 0, 1)
	entry.fill.Size = UDim2.fromScale(fraction, 1)
	entry.fill.BackgroundColor3 = Color3.fromRGB(255, 110, 130)
		:Lerp(Color3.fromRGB(130, 230, 150), fraction)
	local shielded = model:GetAttribute("Shielded") == true
	entry.label.Text = if shielded then "Escudo!" else ""
	entry.label.Visible = shielded
end

local function makeBar(
	_model: Model,
	adornee: BasePart,
	wide: boolean
): (BillboardGui, Frame, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyHealth"
	gui.Size = UDim2.fromOffset(if wide then 110 else 70, 22)
	gui.StudsOffset = Vector3.new(0, adornee.Size.Y * 0.5 + 1.6, 0)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.Adornee = adornee
	gui.Enabled = false

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.fromScale(0.5, 1)
	back.Size = UDim2.new(1, 0, 0, 10)
	back.BackgroundColor3 = Color3.fromRGB(46, 38, 82)
	back.BorderSizePixel = 0
	back.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 1.5
	stroke.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	local label = Instance.new("TextLabel")
	label.Name = "Shield"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 12)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(150, 215, 255)
	label.TextStrokeTransparency = 0.2
	label.Visible = false
	label.Parent = gui

	gui.Parent = Effects.folder()
	return gui, fill, label
end

local function untrack(model: Model)
	local entry = tracked[model]
	if not entry then
		return
	end
	tracked[model] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	entry.bar:Destroy()
end

local function track(instance: Instance)
	if not instance:IsA("Model") or tracked[instance] then
		return
	end
	local model = instance
	local primary = model.PrimaryPart
		or model:WaitForChild("Body", 5)
		or model:WaitForChild("Core", 5)
	if not primary or not primary:IsA("BasePart") or not model.Parent then
		return
	end
	if not CollectionService:HasTag(model, Tags.Enemy) then
		return
	end
	local isDrone = model:GetAttribute("EnemyId") == "drone"
	local bar, fill, label = makeBar(model, primary, not isDrone)

	local motor: Motor6D? = nil
	local eye: BasePart? = nil
	local eyeLight: PointLight? = nil
	if isDrone then
		local foundMotor = primary:FindFirstChild("PropellerMotor")
		motor = if foundMotor and foundMotor:IsA("Motor6D") then foundMotor else nil
		local foundEye = model:FindFirstChild("Eye")
		eye = if foundEye and foundEye:IsA("BasePart") then foundEye else nil
		local foundLight = if eye then eye:FindFirstChild("EyeLight") else nil
		eyeLight = if foundLight and foundLight:IsA("PointLight") then foundLight else nil
	end

	local entry: Tracked = {
		model = model,
		bar = bar,
		fill = fill,
		label = label,
		motor = motor,
		eye = eye,
		eyeLight = eyeLight,
		eyeColor = if eye then eye.Color else nil,
		angle = math.random() * math.pi * 2,
		connections = {},
	}
	tracked[model] = entry
	updateBar(entry)
	for _, name in { "Health", "MaxHealth", "Shielded" } do
		table.insert(
			entry.connections,
			model:GetAttributeChangedSignal(name):Connect(function()
				updateBar(entry)
			end)
		)
	end
	table.insert(
		entry.connections,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				untrack(model)
			end
		end)
	)
end

local function onFx(kind: unknown, position: unknown, target: unknown)
	if typeof(kind) ~= "string" or typeof(position) ~= "Vector3" then
		return
	end
	if position.X ~= position.X or position.Magnitude > 1e7 then
		return
	end
	local root = CharacterState.root
	local distance = if root then (root.Position - position).Magnitude else math.huge

	if kind == "explode" then
		Effects.burst(
			position,
			{ color = Color3.fromRGB(255, 170, 90), count = 30, speed = 18, size = 1.2, light = 14 }
		)
		Effects.burst(position, {
			color = Color3.fromRGB(120, 110, 130),
			count = 12,
			speed = 6,
			size = 2.2,
			lifetime = 1.2,
			texture = Effects.Textures.Smoke,
			light = 0,
		})
		if distance < 30 then
			GravityCamera.shake(0.25, 0.3)
		end
	elseif kind == "spawn" then
		Effects.burst(
			position,
			{ color = Color3.fromRGB(196, 92, 255), count = 18, speed = 8, light = 8 }
		)
	elseif kind == "zap" then
		local to = if typeof(target) == "Vector3" and target.X == target.X then target else position
		Effects.beam(position, to, Color3.fromRGB(255, 96, 210), 0.35, 0.18)
		Effects.burst(
			to,
			{ color = Color3.fromRGB(255, 140, 230), count = 10, speed = 8, light = 6 }
		)
	elseif kind == "core" then
		Effects.burst(
			position,
			{ color = Color3.fromRGB(196, 92, 255), count = 50, speed = 26, size = 1.6, light = 24 }
		)
		if distance < 120 then
			GravityCamera.shake(0.6, 0.6)
		end
	end
end

function EnemyController.start()
	local fxRemote = Net.unreliable("Enemy.Fx")
	fxRemote.OnClientEvent:Connect(onFx)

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
			local primary = model.PrimaryPart
			if primary then
				local health = model:GetAttribute("Health")
				local maxHealth = model:GetAttribute("MaxHealth")
				local hurt = typeof(health) == "number"
					and typeof(maxHealth) == "number"
					and health < maxHealth
				local near = root ~= nil
					and (root.Position - primary.Position).Magnitude <= BAR_DISTANCE
				entry.bar.Enabled = hurt or near
			end
			local motor = entry.motor
			if motor then
				entry.angle = (entry.angle + dt * PROPELLER_SPEED) % (math.pi * 2)
				motor.Transform = CFrame.Angles(0, entry.angle, 0)
			end
			local eye = entry.eye
			local color = entry.eyeColor
			if eye and color then
				local charging = model:GetAttribute("State") == "charge"
				local pulse = if charging then math.abs(math.sin(now * 18)) else 0
				eye.Color = color:Lerp(Color3.new(1, 1, 1), pulse * 0.6)
				local light = entry.eyeLight
				if light then
					light.Brightness = if charging
						then EYE_CHARGE * (0.6 + 0.4 * pulse)
						else EYE_NORMAL
				end
			end
		end
	end)
end

return EnemyController
