--!strict
-- Third-person camera that follows the character around a round planet.
--
-- Roblox's default camera always keeps world +Y as "up", which turns upside
-- down when you walk to the bottom of a planet. This camera keeps its own
-- "up" that smoothly follows the character's up, so the horizon always looks
-- level, like in Mario Galaxy.
--
-- Controls: hold the right mouse button and drag, or use the gamepad right
-- stick, or the left/right arrow keys, to orbit. Mouse wheel zooms. On a
-- phone, drag a finger on an empty part of the screen to orbit and pinch to
-- zoom.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local RocketRide = require(Shared:WaitForChild("Util"):WaitForChild("RocketRide"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local Settings = Config.Camera

local RENDER_STEP_NAME = "CuteSpaceMinersCamera"
local STICK_DEADZONE = 0.15
local COLLISION_PADDING = 0.6
local RIDE_DISTANCE = 34 -- camera distance while riding a rocket
local MAX_VERTICAL_LAG = 4 -- studs the focus may trail up or down
local SNAP_DISTANCE = 60 -- farther than this in one frame: jump there

local GravityCamera = {}

local player = Players.LocalPlayer

local up = Vector3.yAxis
local forward = -Vector3.zAxis -- horizontal direction the camera faces
local pitch = Settings.DefaultPitch
local distance = Settings.Distance
local focus: Vector3? = nil

-- Screen shake (from GravityCamera.shake) and a temporary point to look at
-- (from GravityCamera.lookAt), for story moments.
local shakeStrength = 0
local shakeTimeLeft = 0
local shakeDuration = 1
local lookTarget: Vector3? = nil
local lookTimeLeft = 0
local LOOK_TURN_SPEED = 3

local rotating = false
local stickInput = Vector2.zero

-- Fingers that started on an empty part of the screen (not on the
-- thumbstick or a button), with where each one was last frame.
local cameraTouches: { [InputObject]: Vector3 } = {}
local touchYaw = 0
local touchTilt = 0
local pinchDistance: number? = nil

local ignoredRocket: Instance? = nil -- rocket left out of the camera ray
-- Riding a rocket: the camera slides behind it, looking where it goes.
local CHASE_TURN = 3 -- how fast the chase direction follows the rocket
local CHASE_FULL_SPEED = 200 -- studs/s at which the camera is fully behind
local lastSeatPosition: Vector3? = nil
local chaseLook: Vector3? = nil
local chaseUp: Vector3? = nil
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
	return Gravity.upAt(position, fallback)
end

local function readRotationInput(dt: number): (number, number)
	local yaw = 0
	local tilt = 0

	if rotating then
		local delta = UserInputService:GetMouseDelta()
		yaw += delta.X * Settings.MouseSensitivity
		tilt += delta.Y * Settings.MouseSensitivity
	end

	yaw += touchYaw
	tilt += touchTilt
	touchYaw = 0
	touchTilt = 0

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
	-- In a rocket the hidden body trails the seat by a frame: use the seat.
	local riding = RocketRide.seatOf(root.Parent)
	local targetUp = gravityUp(if riding then riding.Position else root.Position, up)
	local newUp = up:Lerp(targetUp, VectorMath.smoothAlpha(Settings.UpFollow, dt))
	newUp = if newUp.Magnitude > 1e-3 then newUp.Unit else targetUp
	forward = VectorMath.rotationBetween(up, newUp):VectorToWorldSpace(forward)
	up = newUp
	forward = VectorMath.tangent(forward, up)

	local yaw, tilt = readRotationInput(dt)
	forward = CFrame.fromAxisAngle(up, -yaw):VectorToWorldSpace(forward)
	pitch = math.clamp(pitch - tilt, Settings.MinPitch, Settings.MaxPitch)

	-- Turn smoothly toward a story event, if one asked for it.
	local lookAtPoint = lookTarget
	if lookAtPoint then
		lookTimeLeft -= dt
		if lookTimeLeft <= 0 then
			lookTarget = nil
		else
			local toTarget = lookAtPoint - (root.Position + up * Settings.FocusHeight)
			local flat = VectorMath.projectOnPlane(toTarget, up)
			if flat.Magnitude > 1 then
				local alpha = VectorMath.smoothAlpha(LOOK_TURN_SPEED, dt)
				forward = VectorMath.tangent(forward:Lerp(flat.Unit, alpha), up)
				local elevation = math.atan2(toTarget:Dot(up), flat.Magnitude)
				local wanted = math.clamp(elevation, Settings.MinPitch, Settings.MaxPitch)
				pitch += (wanted - pitch) * alpha
			end
		end
	end

	local right = forward:Cross(up)
	local look = CFrame.fromAxisAngle(right, pitch):VectorToWorldSpace(forward)
	local viewUp = up

	-- In a flying rocket, blend toward a view from behind, along its
	-- motion, so you see it fly forward; at low speed (countdown, touchdown)
	-- the normal camera is back.
	local ridingSeat = riding
	if ridingSeat then
		local seatPosition = ridingSeat.Position
		local previous = lastSeatPosition
		if previous and dt > 0 then
			local velocity = (seatPosition - previous) / dt
			local speed = velocity.Magnitude
			if speed > 1 then
				local direction = velocity / speed
				local current = chaseLook
				chaseLook = if current
					then current:Lerp(direction, VectorMath.smoothAlpha(CHASE_TURN, dt))
					else direction
			end
			local chase = chaseLook
			local weight = math.clamp(speed / CHASE_FULL_SPEED, 0, 1)
			if chase and chase.Magnitude > 0.05 and weight > 0 then
				local blended = look:Lerp(chase.Unit, weight)
				if blended.Magnitude > 0.05 then
					look = blended.Unit
				end
			end
		end
		lastSeatPosition = seatPosition
		-- An up that turns with the view, so looking straight up or down
		-- (climb and landing) never flips the picture.
		chaseUp = VectorMath.tangent((chaseUp or up):Lerp(up, VectorMath.smoothAlpha(2, dt)), look)
		viewUp = chaseUp :: Vector3
	else
		lastSeatPosition = nil
		chaseLook = nil
		chaseUp = nil
	end

	-- Riding a rocket, follow its seat exactly (it can move thousands of
	-- studs per second) and look at it from outside.
	local seat = RocketRide.seatOf(root.Parent)
	local rocket = seat and seat.Parent
	local target = (if seat then seat.Position else root.Position) + up * Settings.FocusHeight
	-- Follow along the ground quickly, but up and down more gently, so small
	-- bumps and steps under the feet do not shake the picture.
	local current: Vector3 = target
	local previousFocus = focus
	if previousFocus and not seat then
		local delta = target - previousFocus
		local vertical = up * delta:Dot(up)
		local along = delta - vertical
		current = previousFocus
			+ along * VectorMath.smoothAlpha(Settings.FocusFollow, dt)
			+ vertical * VectorMath.smoothAlpha(Settings.FocusFollowVertical, dt)
		-- Never trail far behind (long falls, teleports).
		local behind = target - current
		local behindUp = behind:Dot(up)
		if math.abs(behindUp) > MAX_VERTICAL_LAG then
			current += up * (behindUp - math.sign(behindUp) * MAX_VERTICAL_LAG)
		end
		if delta.Magnitude > SNAP_DISTANCE then
			current = target
		end
	end
	focus = current

	-- Pull the camera in if something (like the planet) is in the way.
	local offset = -look * (if rocket then math.max(distance, RIDE_DISTANCE) else distance)
	if rocket ~= ignoredRocket and root.Parent then
		ignoredRocket = rocket
		rayParams.FilterDescendantsInstances = if rocket
			then { root.Parent :: Instance, rocket }
			else { root.Parent :: Instance }
	end
	local hit = Workspace:Raycast(current, offset, rayParams)
	local cameraPosition = if hit
		then current + offset.Unit * math.max(hit.Distance - COLLISION_PADDING, 0.5)
		else current + offset

	local cameraCFrame = CFrame.lookAt(cameraPosition, cameraPosition + look, viewUp)
	if shakeTimeLeft > 0 then
		shakeTimeLeft = math.max(shakeTimeLeft - dt, 0)
		local amount = shakeStrength * (shakeTimeLeft / shakeDuration)
		local t = os.clock() * 40
		cameraCFrame *= CFrame.new(math.noise(t, 0.3) * amount, math.noise(0.7, t) * amount, 0) * CFrame.Angles(
			0,
			0,
			math.noise(t, t) * amount * 0.02
		)
	end
	camera.CFrame = cameraCFrame
	camera.Focus = CFrame.new(current)
end

local function countCameraTouches(): number
	local count = 0
	for _ in cameraTouches do
		count += 1
	end
	return count
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch then
		cameraTouches[input] = input.Position
		pinchDistance = nil
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		rotating = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	if input.UserInputType == Enum.UserInputType.Touch then
		cameraTouches[input] = nil
		pinchDistance = nil
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		rotating = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stickInput = Vector2.zero
	end
end

local function onTouchMoved(input: InputObject)
	local last = cameraTouches[input]
	if not last then
		return
	end
	local count = countCameraTouches()
	if count == 1 then
		local delta = input.Position - last
		touchYaw += delta.X * Settings.TouchSensitivity
		touchTilt += delta.Y * Settings.TouchSensitivity
	elseif count == 2 then
		-- Pinch: zoom by how much the two fingers moved apart.
		local positions = {}
		for touch, position in cameraTouches do
			table.insert(positions, if touch == input then input.Position else position)
		end
		local spread = (positions[1] - positions[2]).Magnitude
		local previous = pinchDistance
		if previous then
			distance = math.clamp(
				distance - (spread - previous) * Settings.PinchZoomSpeed,
				Settings.MinDistance,
				Settings.MaxDistance
			)
		end
		pinchDistance = spread
	end
	cameraTouches[input] = input.Position
end

local function onInputChanged(input: InputObject, gameProcessed: boolean)
	if input.UserInputType == Enum.UserInputType.Touch then
		onTouchMoved(input)
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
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
	ignoredRocket = nil
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if root then
		up = gravityUp(root.Position, root.CFrame.UpVector)
		forward = VectorMath.tangent(root.CFrame.LookVector, up)
		pitch = Settings.DefaultPitch
		focus = nil
	end
end

-- Shakes the view (an explosion, a giant robot stomping). `strength` is in
-- studs; it fades out over `duration` seconds.
function GravityCamera.shake(strength: number, duration: number)
	if strength >= shakeStrength * (shakeTimeLeft / shakeDuration) then
		shakeStrength = strength
		shakeDuration = math.max(duration, 0.05)
		shakeTimeLeft = shakeDuration
	end
end

-- Turns the camera toward a point in the world for a few seconds (the
-- player can still look around afterwards).
function GravityCamera.lookAt(point: Vector3, duration: number)
	lookTarget = point
	lookTimeLeft = duration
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
