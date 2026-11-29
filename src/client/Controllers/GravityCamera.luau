--!strict
-- Third-person camera that follows the character around a round planet.
--
-- Roblox's default camera always keeps world +Y as "up", which turns upside
-- down when you walk to the bottom of a planet. This camera keeps its own
-- "up" that smoothly follows the character's up, so the horizon always looks
-- level, like in Mario Galaxy.
--
-- Controls: hold the right mouse button and drag, or use the gamepad right
-- stick, or the left/right arrow keys, to orbit. Mouse wheel zooms.
-- (Touch drag comes with the mobile controls in a later step.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local Settings = Config.Camera

local RENDER_STEP_NAME = "CuteSpaceMinersCamera"
local STICK_DEADZONE = 0.15
local COLLISION_PADDING = 0.6

local GravityCamera = {}

local player = Players.LocalPlayer

local up = Vector3.yAxis
local forward = -Vector3.zAxis -- horizontal direction the camera faces
local pitch = Settings.DefaultPitch
local distance = Settings.Distance
local focus: Vector3? = nil

local rotating = false
local stickInput = Vector2.zero

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function getRoot(): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- "Up" comes from planet gravity, like in the character controller, so a
-- tumbling body (for example after dying) does not roll the camera.
local function gravityUp(position: Vector3, fallback: Vector3): Vector3
	local gravity = Gravity.accelerationAt(position)
	if gravity.Magnitude > 1e-3 then
		return -gravity.Unit
	end
	return fallback
end

local function readRotationInput(dt: number): (number, number)
	local yaw = 0
	local tilt = 0

	if rotating then
		local delta = UserInputService:GetMouseDelta()
		yaw += delta.X * Settings.MouseSensitivity
		tilt += delta.Y * Settings.MouseSensitivity
	end

	if stickInput.Magnitude > STICK_DEADZONE then
		yaw += stickInput.X * Settings.StickSpeed * dt
		tilt -= stickInput.Y * Settings.StickSpeed * dt
	end

	if not UserInputService:GetFocusedTextBox() then
		if UserInputService:IsKeyDown(Enum.KeyCode.Left) then
			yaw -= Settings.KeySpeed * dt
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Right) then
			yaw += Settings.KeySpeed * dt
		end
	end

	return yaw, tilt
end

local function update(dt: number)
	local camera = Workspace.CurrentCamera
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end

	local root = getRoot()
	if not root then
		return
	end

	-- Follow the character's up smoothly, carrying "forward" along so the
	-- view does not spin while walking around the planet.
	local targetUp = gravityUp(root.Position, up)
	local newUp = up:Lerp(targetUp, VectorMath.smoothAlpha(Settings.UpFollow, dt))
	newUp = if newUp.Magnitude > 1e-3 then newUp.Unit else targetUp
	forward = VectorMath.rotationBetween(up, newUp):VectorToWorldSpace(forward)
	up = newUp
	forward = VectorMath.tangent(forward, up)

	local yaw, tilt = readRotationInput(dt)
	forward = CFrame.fromAxisAngle(up, -yaw):VectorToWorldSpace(forward)
	pitch = math.clamp(pitch - tilt, Settings.MinPitch, Settings.MaxPitch)

	local right = forward:Cross(up)
	local look = CFrame.fromAxisAngle(right, pitch):VectorToWorldSpace(forward)

	local target = root.Position + up * Settings.FocusHeight
	local current: Vector3 = if focus
		then focus:Lerp(target, VectorMath.smoothAlpha(Settings.FocusFollow, dt))
		else target
	focus = current

	-- Pull the camera in if something (like the planet) is in the way.
	local offset = -look * distance
	local hit = Workspace:Raycast(current, offset, rayParams)
	local cameraPosition = if hit
		then current + offset.Unit * math.max(hit.Distance - COLLISION_PADDING, 0.5)
		else current + offset

	camera.CFrame = CFrame.lookAt(cameraPosition, cameraPosition + look, up)
	camera.Focus = CFrame.new(current)
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rotating = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rotating = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stickInput = Vector2.zero
	end
end

local function onInputChanged(input: InputObject, gameProcessed: boolean)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stickInput = Vector2.new(input.Position.X, input.Position.Y)
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
		distance = math.clamp(
			distance - input.Position.Z * Settings.ZoomStep,
			Settings.MinDistance,
			Settings.MaxDistance
		)
	end
end

-- Start behind the character when it spawns.
local function onCharacterAdded(character: Model)
	rayParams.FilterDescendantsInstances = { character }
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if root then
		up = gravityUp(root.Position, root.CFrame.UpVector)
		forward = VectorMath.tangent(root.CFrame.LookVector, up)
		pitch = Settings.DefaultPitch
		focus = nil
	end
end

function GravityCamera.start()
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.InputChanged:Connect(onInputChanged)

	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, update)
end

return GravityCamera
