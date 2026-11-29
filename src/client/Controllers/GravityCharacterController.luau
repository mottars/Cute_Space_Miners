--!strict
-- Lets the local player walk, run and jump all the way around a small round
-- planet, Mario Galaxy style.
--
-- How it works: Roblox's Humanoid only knows "down" as world -Y, so we put it
-- in PlatformStand (it stops moving the body) and drive the character
-- ourselves every physics step:
--   * "up" is the opposite of the planet gravity at the character's position;
--   * a ray toward the ground keeps the body hovering at hip height;
--   * input moves the character along the ground, relative to the camera;
--   * an AlignOrientation keeps the body upright and facing where it walks.
-- The character is simulated on this client (Roblox gives players network
-- ownership of their own character), so the server just sees it move.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local CharacterAnimator =
	require(script.Parent.Parent:WaitForChild("Character"):WaitForChild("CharacterAnimator"))

local Movement = Config.Movement

local JUMP_ACTION = "CuteSpaceMinersJump"
local DEFAULT_HIP_HEIGHT = 2 -- R6 avatars report HipHeight 0

-- Humanoid states that would fight our controller.
local DISABLED_STATES = {
	Enum.HumanoidStateType.Running,
	Enum.HumanoidStateType.RunningNoPhysics,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.Freefall,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Swimming,
	Enum.HumanoidStateType.Flying,
	Enum.HumanoidStateType.StrafingNoPhysics,
	Enum.HumanoidStateType.Landed,
}

local GravityCharacterController = {}

local player = Players.LocalPlayer

-- Roblox's control module turns keyboard / gamepad / touch input into a move
-- vector. Typed as any because PlayerModule is not part of the type database.
local controls: any = nil

local jumpBufferTimer = 0
local cleanupCurrent: (() -> ())? = nil

local function getMoveVector(): Vector3
	if controls then
		return controls:GetMoveVector()
	end
	return Vector3.zero
end

-- Converts the input stick into a direction on the ground, relative to where
-- the camera looks: forward on the stick = away from the camera.
local function getWorldMoveDirection(up: Vector3): Vector3
	local input = getMoveVector()
	if input.Magnitude < 0.01 then
		return Vector3.zero
	end

	local cameraCFrame = Workspace.CurrentCamera.CFrame
	local forward = VectorMath.projectOnPlane(cameraCFrame.LookVector, up)
	if forward.Magnitude < 0.05 then
		-- Looking straight down: use the camera's top edge as "forward".
		forward = VectorMath.projectOnPlane(cameraCFrame.UpVector, up)
	end
	forward = VectorMath.tangent(forward, up)
	local right = forward:Cross(up)

	local direction = right * input.X - forward * input.Z
	if direction.Magnitude > 1 then
		direction = direction.Unit
	end
	return direction
end

local function onJumpAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	_input: InputObject
): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin then
		jumpBufferTimer = Movement.JumpBuffer
	end
	return Enum.ContextActionResult.Sink
end

local function setupCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root or character.Parent == nil then
		return
	end

	-- Hand control of the body over to this script.
	for _, state in DISABLED_STATES do
		humanoid:SetStateEnabled(state, false)
	end
	humanoid.AutoRotate = false
	humanoid.PlatformStand = true

	-- Only the root part touches the world; arms and legs pass through
	-- pebbles instead of snagging on them.
	-- (Parts added later, like accessories loading in, are picked up too.)
	local limbs: { BasePart } = {}
	local function trackLimb(descendant: Instance)
		if descendant:IsA("BasePart") and descendant ~= root then
			table.insert(limbs, descendant)
		end
	end
	for _, descendant in character:GetDescendants() do
		trackLimb(descendant)
	end
	local limbAddedConnection = character.DescendantAdded:Connect(trackLimb)
	root.CanCollide = true

	local attachment = Instance.new("Attachment")
	attachment.Name = "GravityAlignAttachment"
	attachment.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Name = "GravityAlign"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = false
	align.MaxTorque = math.huge
	align.MaxAngularVelocity = math.huge
	align.Responsiveness = Movement.TurnResponsiveness
	align.CFrame = root.CFrame.Rotation
	align.Parent = root

	local animator: CharacterAnimator.CharacterAnimator = CharacterAnimator.new(character, humanoid)

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }
	rayParams.IgnoreWater = true

	local up = root.CFrame.UpVector
	local facing = root.CFrame.LookVector
	local coyoteTimer = 0
	local jumpGraceTimer = 0

	local function step(dt: number)
		if humanoid.Health <= 0 then
			-- Keep pulling the body toward the planet so it does not drift
			-- off into space while waiting to respawn.
			root.AssemblyLinearVelocity += Gravity.accelerationAt(root.Position) * dt
			return
		end

		for _, limb in limbs do
			if limb.CanCollide then
				limb.CanCollide = false
			end
		end

		-- Read every frame: the avatar's size can change after it loads.
		local hipHeight = if humanoid.HipHeight > 0 then humanoid.HipHeight else DEFAULT_HIP_HEIGHT
		local standHeight = hipHeight + root.Size.Y / 2

		local position = root.Position
		local gravity = Gravity.accelerationAt(position)
		local gravityStrength = gravity.Magnitude
		if gravityStrength > 1e-3 then
			up = -gravity / gravityStrength
		end

		jumpBufferTimer = math.max(jumpBufferTimer - dt, 0)
		jumpGraceTimer = math.max(jumpGraceTimer - dt, 0)
		coyoteTimer = math.max(coyoteTimer - dt, 0)

		local velocity = root.AssemblyLinearVelocity
		local upSpeed = velocity:Dot(up)
		local groundVelocity = velocity - up * upSpeed

		-- Ground check: a ray from the body toward the planet.
		local hit: RaycastResult? = nil
		if jumpGraceTimer <= 0 then
			hit = Workspace:Raycast(
				position,
				-up * (standHeight + Movement.GroundProbeExtra),
				rayParams
			)
		end
		local grounded = hit ~= nil

		if hit then
			-- Hover at hip height like a normal Humanoid would.
			upSpeed = (standHeight - hit.Distance) * Movement.HoverStiffness
			coyoteTimer = Movement.CoyoteTime
		else
			upSpeed = math.max(upSpeed - gravityStrength * dt, -Movement.MaxFallSpeed)
		end

		if jumpBufferTimer > 0 and (grounded or coyoteTimer > 0) then
			upSpeed = Movement.JumpSpeed
			grounded = false
			jumpBufferTimer = 0
			coyoteTimer = 0
			jumpGraceTimer = Movement.JumpGrace
		end

		local moveDirection = getWorldMoveDirection(up)
		local targetVelocity = moveDirection * Movement.WalkSpeed
		local acceleration = if grounded
			then Movement.GroundAcceleration
			else Movement.AirAcceleration
		groundVelocity = VectorMath.projectOnPlane(groundVelocity, up)
			:Lerp(targetVelocity, VectorMath.smoothAlpha(acceleration, dt))

		root.AssemblyLinearVelocity = groundVelocity + up * upSpeed

		if moveDirection.Magnitude > 0.1 then
			facing = moveDirection
		end
		facing = VectorMath.tangent(facing, up)
		align.CFrame = VectorMath.lookAlong(Vector3.zero, facing, up)

		local groundSpeed = groundVelocity.Magnitude
		if grounded then
			if groundSpeed < 1 then
				animator:update("Idle", 0)
			elseif groundSpeed < Movement.WalkSpeed * 0.6 then
				animator:update("Walk", groundSpeed)
			else
				animator:update("Run", groundSpeed)
			end
		elseif upSpeed > 0 then
			animator:update("Jump", groundSpeed)
		else
			animator:update("Fall", groundSpeed)
		end
	end

	local connection = RunService.PreSimulation:Connect(step)
	local diedConnection = humanoid.Died:Connect(function()
		align.Enabled = false
	end)

	cleanupCurrent = function()
		connection:Disconnect()
		diedConnection:Disconnect()
		limbAddedConnection:Disconnect()
		animator:destroy()
		align:Destroy()
		attachment:Destroy()
	end
end

local function teardown()
	local cleanup = cleanupCurrent
	cleanupCurrent = nil
	if cleanup then
		cleanup()
	end
end

function GravityCharacterController.start()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local playerModule = require(playerScripts:WaitForChild("PlayerModule") :: ModuleScript) :: any
	controls = playerModule:GetControls()

	-- Our own jump (Space / gamepad A) replaces Roblox's, which needs the
	-- Humanoid. On-screen touch buttons arrive with the combat controls.
	ContextActionService:BindActionAtPriority(
		JUMP_ACTION,
		onJumpAction,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA
	)

	player.CharacterAdded:Connect(function(character)
		teardown()
		setupCharacter(character)
	end)
	player.CharacterRemoving:Connect(teardown)
	if player.Character then
		setupCharacter(player.Character)
	end
end

return GravityCharacterController
