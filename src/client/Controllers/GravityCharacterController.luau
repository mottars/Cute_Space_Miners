--!strict
-- Lets the local player walk, run, jump, dash and swim all the way around a
-- round planet, Mario Galaxy style.
--
-- How it works: Roblox's Humanoid only knows "down" as world -Y, so we put it
-- in PlatformStand (it stops moving the body) and drive the character
-- ourselves every physics step:
--   * "up" is the opposite of the planet gravity at the character's position;
--   * a ray toward the ground keeps the body hovering at hip height;
--   * input moves the character along the ground, relative to the camera;
--   * in terrain water the character swims instead (jump swims up);
--   * an AlignOrientation keeps the body upright and facing where it walks.
-- The character is simulated on this client (Roblox gives players network
-- ownership of their own character), so the server just sees it move.
-- What the character is doing is published in Character/CharacterState.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local RocketRide = require(Shared:WaitForChild("Util"):WaitForChild("RocketRide"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local Client = script.Parent.Parent
local CharacterAnimator =
	require(Client:WaitForChild("Character"):WaitForChild("CharacterAnimator"))
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))

local Movement = Config.Movement

local DEFAULT_HIP_HEIGHT = 2 -- R6 avatars report HipHeight 0
local VOXEL = 4 -- terrain voxel size in studs
local SURFACE_PROBE = 1.6 -- studs above the body centre checked for water
local SWIM_TILT = math.rad(70) -- how far the body leans forward while swimming
local WATER_EXIT_JUMP = 0.8 -- jump strength when leaping out of water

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
local dashRequested = false
local cleanupCurrent: (() -> ())? = nil

local function getMoveVector(): Vector3
	if controls and not ActionInput.isBlocked() then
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

-- True when the terrain voxel containing this point is mostly water.
local function isWater(position: Vector3): boolean
	local corner = Vector3.new(
		math.floor(position.X / VOXEL) * VOXEL,
		math.floor(position.Y / VOXEL) * VOXEL,
		math.floor(position.Z / VOXEL) * VOXEL
	)
	local region = Region3.new(corner, corner + Vector3.one * VOXEL)
	local ok, materials, occupancies = pcall(function()
		return Workspace.Terrain:ReadVoxels(region, VOXEL)
	end)
	if not ok then
		return false
	end
	local material = materials[1][1][1]
	return material == Enum.Material.Water and occupancies[1][1][1] > 0.5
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
	-- Hides Roblox's own touch jump button; ours comes from ActionInput.
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0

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
	CharacterState.setActionPlayer(function(name, speed)
		animator:playAction(name, speed)
	end)

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }
	rayParams.IgnoreWater = true

	local up = root.CFrame.UpVector
	local facing = root.CFrame.LookVector
	local coyoteTimer = 0
	local jumpGraceTimer = 0
	local dashTimer = 0
	local dashCooldown = 0
	local dashDirection = facing
	local airDashesLeft = Movement.AirDashes
	-- Smoothing state: a filtered distance to the ground (so small bumps in
	-- the terrain do not shake the body), whether we stood on the ground last
	-- step, how long we have been in the air, and the walk/run pose.
	local groundDistance: number? = nil
	local wasGrounded = false
	local airTime = 0
	local jumped = false
	local running = false

	CharacterState.character = character
	CharacterState.root = root
	CharacterState.humanoid = humanoid

	-- Inside a rocket the body is hidden and held on the cabin seat.
	local riding = false
	local function setRiding(on: boolean)
		if riding == on then
			return
		end
		riding = on
		root.CanCollide = not on
		for _, descendant in character:GetDescendants() do
			if descendant:IsA("BasePart") or descendant:IsA("Decal") then
				descendant.LocalTransparencyModifier = if on then 1 else 0
			end
		end
	end

	local function step(dt: number)
		local seat = RocketRide.seatOf(character)
		if seat and humanoid.Health > 0 then
			setRiding(true)
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = seat.CFrame
			align.CFrame = seat.CFrame.Rotation
			up = seat.CFrame.UpVector
			facing = seat.CFrame.LookVector
			CharacterState.grounded = true
			CharacterState.swimming = false
			CharacterState.dashing = false
			return
		end
		setRiding(false)

		if humanoid.Health <= 0 then
			-- Keep pulling the body toward the planet so it does not drift
			-- off into space while waiting to respawn.
			root.AssemblyLinearVelocity += Gravity.accelerationAt(root.Position) * dt
			CharacterState.grounded = false
			CharacterState.dashing = false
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
		dashTimer = math.max(dashTimer - dt, 0)
		dashCooldown = math.max(dashCooldown - dt, 0)

		local velocity = root.AssemblyLinearVelocity + CharacterState.takeImpulse()
		local upSpeed = velocity:Dot(up)
		local groundVelocity = velocity - up * upSpeed

		local swimming = isWater(position)
		local moveDirection = getWorldMoveDirection(up)
		local speedMultiplier = CharacterState.speedMultiplier()

		-- Ground check: a ray from the body toward the planet.
		-- Standing on the ground already, look a little farther down so
		-- walking downhill or over a bump does not count as a fall.
		local hit: RaycastResult? = nil
		if jumpGraceTimer <= 0 then
			local probe = standHeight
				+ Movement.GroundProbeExtra
				+ (if wasGrounded then Movement.GroundSnap else 0)
			hit = Workspace:Raycast(position, -up * probe, rayParams)
		end
		local grounded = hit ~= nil and not swimming
		if hit and not swimming then
			local previous = groundDistance
			if previous and wasGrounded then
				local alpha = VectorMath.smoothAlpha(Movement.GroundSmoothing, dt)
				groundDistance = previous + (hit.Distance - previous) * alpha
			else
				groundDistance = hit.Distance
			end
		else
			groundDistance = nil
		end

		if swimming then
			-- Water holds you up: no gravity, swim up with the jump button,
			-- float at the surface, sink slowly otherwise.
			local atSurface = not isWater(position + up * SURFACE_PROBE)
			local targetUp: number
			if ActionInput.isDown("Jump") then
				targetUp = Movement.SwimUpSpeed
			elseif atSurface then
				targetUp = 0
			else
				targetUp = -Movement.SwimSinkSpeed
			end
			upSpeed += (targetUp - upSpeed) * VectorMath.smoothAlpha(Movement.SwimAcceleration, dt)
			-- Never sink into the riverbed or the seabed.
			if hit and hit.Distance < standHeight then
				upSpeed = math.max(upSpeed, (standHeight - hit.Distance) * Movement.HoverStiffness)
			end
			if atSurface and jumpBufferTimer > 0 then
				upSpeed = Movement.JumpSpeed * WATER_EXIT_JUMP
				jumpBufferTimer = 0
				jumpGraceTimer = Movement.JumpGrace
			end
			airDashesLeft = Movement.AirDashes
			coyoteTimer = 0
		elseif hit then
			-- Hover at hip height like a normal Humanoid would, following
			-- the filtered ground distance so terrain bumps stay smooth.
			local distanceNow = groundDistance or hit.Distance
			upSpeed = math.clamp(
				(standHeight - distanceNow) * Movement.HoverStiffness,
				-Movement.MaxHoverSpeed,
				Movement.MaxHoverSpeed
			)
			coyoteTimer = Movement.CoyoteTime
			airDashesLeft = Movement.AirDashes
		else
			upSpeed = math.max(upSpeed - gravityStrength * dt, -Movement.MaxFallSpeed)
		end

		if not swimming and jumpBufferTimer > 0 and (grounded or coyoteTimer > 0) then
			local relativeGravity = math.clamp(gravityStrength / Config.Gravity.OneG, 0.05, 4)
			upSpeed = Movement.JumpSpeed * relativeGravity ^ Movement.JumpGravityExponent
			grounded = false
			jumped = true
			jumpBufferTimer = 0
			coyoteTimer = 0
			jumpGraceTimer = Movement.JumpGrace
		end

		-- Dash: a short burst along the ground (once in the air until you
		-- land again).
		if dashRequested then
			dashRequested = false
			if dashCooldown <= 0 and (grounded or swimming or airDashesLeft > 0) then
				if not grounded and not swimming then
					airDashesLeft -= 1
				end
				dashDirection = if moveDirection.Magnitude > 0.1
					then moveDirection.Unit
					else VectorMath.tangent(facing, up)
				dashTimer = Movement.DashDuration
				dashCooldown = Movement.DashCooldown
				animator:playAction("Lunge", 1.6)
			end
		end

		local dashing = dashTimer > 0
		if dashing then
			dashDirection = VectorMath.tangent(dashDirection, up)
			groundVelocity = dashDirection * Movement.DashSpeed
			if not grounded and not swimming then
				-- An air dash floats for a moment instead of falling.
				upSpeed = math.max(upSpeed, 0)
			end
		else
			local topSpeed = (if swimming then Movement.SwimSpeed else Movement.WalkSpeed)
				* speedMultiplier
			local targetVelocity = moveDirection * topSpeed
			local acceleration = if grounded
				then Movement.GroundAcceleration
				elseif swimming then Movement.SwimAcceleration
				else Movement.AirAcceleration
			groundVelocity = VectorMath.projectOnPlane(groundVelocity, up)
				:Lerp(targetVelocity, VectorMath.smoothAlpha(acceleration, dt))
		end

		root.AssemblyLinearVelocity = groundVelocity + up * upSpeed

		if dashing then
			facing = dashDirection
		elseif moveDirection.Magnitude > 0.1 then
			facing = moveDirection
		end
		facing = VectorMath.tangent(facing, up)
		align.CFrame = VectorMath.lookAlong(Vector3.zero, facing, up)
		if swimming and groundVelocity.Magnitude > 2 then
			-- Swim lying down, head first, instead of standing up.
			align.CFrame *= CFrame.Angles(-SWIM_TILT, 0, 0)
		end

		wasGrounded = grounded
		if grounded or swimming then
			airTime = 0
			jumped = false
		else
			airTime += dt
		end

		-- Poses change with some margin, so a speed or a ground contact that
		-- flickers for a frame does not restart the animation (that looks
		-- like trembling).
		local groundSpeed = groundVelocity.Magnitude
		if running then
			running = groundSpeed > Movement.WalkSpeed * 0.5
		else
			running = groundSpeed > Movement.WalkSpeed * 0.65
		end
		if swimming then
			animator:update(if groundSpeed > 2 then "Swim" else "SwimIdle", groundSpeed)
		elseif grounded or (not jumped and airTime < Movement.FallPoseDelay) then
			if groundSpeed < 1 then
				animator:update("Idle", 0)
			elseif not running then
				animator:update("Walk", groundSpeed)
			else
				animator:update("Run", groundSpeed)
			end
		elseif upSpeed > 0 then
			animator:update("Jump", groundSpeed)
		else
			animator:update("Fall", groundSpeed)
		end

		CharacterState.up = up
		CharacterState.facing = facing
		CharacterState.gravity = gravity
		CharacterState.grounded = grounded
		CharacterState.swimming = swimming
		CharacterState.dashing = dashing
	end

	local connection = RunService.PreSimulation:Connect(step)
	local diedConnection = humanoid.Died:Connect(function()
		align.Enabled = false
	end)

	cleanupCurrent = function()
		connection:Disconnect()
		diedConnection:Disconnect()
		limbAddedConnection:Disconnect()
		CharacterState.setActionPlayer(nil)
		animator:destroy()
		align:Destroy()
		attachment:Destroy()
		if CharacterState.character == character then
			CharacterState.character = nil
			CharacterState.root = nil
			CharacterState.humanoid = nil
			CharacterState.grounded = false
			CharacterState.swimming = false
			CharacterState.dashing = false
		end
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

	-- Our own jump and dash (see Input/ActionInput for the buttons).
	ActionInput.onBegan("Jump", function()
		jumpBufferTimer = Movement.JumpBuffer
	end)
	ActionInput.onBegan("Dash", function()
		dashRequested = true
	end)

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
