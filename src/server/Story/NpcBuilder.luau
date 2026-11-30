--!strict
-- Builds a villager: an R15 rig made from a HumanoidDescription (body
-- colours and scales only, no catalog items), a little hat or hair piece made
-- of parts, and a name tag. When the rig cannot be made (no connection to the
-- avatar service, for example) a simple part-built character is used.
--
-- The rig is returned unparented with its root anchored. Call
-- NpcBuilder.startIdle(model) once it is in the Workspace.

local Players = game:GetService("Players")

local Build = require(script.Parent:WaitForChild("Build"))
local NpcData = require(script.Parent:WaitForChild("NpcData"))

local IDLE_ANIMATION = "rbxassetid://507766666" -- Roblox's default R15 idle

local NpcBuilder = {}

local function describe(npc: NpcData.Npc): HumanoidDescription
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = npc.skin
	description.LeftArmColor = npc.skin
	description.RightArmColor = npc.skin
	description.TorsoColor = npc.shirt
	description.LeftLegColor = npc.pants
	description.RightLegColor = npc.pants
	description.HeightScale = npc.height
	description.WidthScale = if npc.height < 0.9 then 0.85 else 1
	description.DepthScale = if npc.height < 0.9 then 0.85 else 1
	description.HeadScale = if npc.height < 0.9 then 1.2 else 1
	description.BodyTypeScale = 0
	description.ProportionScale = 0
	return description
end

local function makeRig(npc: NpcData.Npc): Model?
	local description = describe(npc)
	local ok, result = pcall(function(): Model
		return Players:CreateHumanoidModelFromDescriptionAsync(
			description,
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok then
		-- Older engines only have the synchronous version.
		ok, result = pcall(function(): Model
			return (Players :: any):CreateHumanoidModelFromDescription(
				description,
				Enum.HumanoidRigType.R15
			)
		end)
	end
	if ok and typeof(result) == "Instance" and result:IsA("Model") then
		return result
	end
	warn("[NpcBuilder] could not make a rig for", npc.id, result)
	return nil
end

-- A plain character made of parts, welded to an anchored root.
local function simpleCharacter(npc: NpcData.Npc): (Model, BasePart, BasePart, number)
	local model = Instance.new("Model")
	local h = npc.height
	local root = Build.part(
		model,
		"HumanoidRootPart",
		Enum.PartType.Block,
		Vector3.new(2, 2, 1) * h,
		CFrame.identity,
		npc.shirt
	)
	root.Transparency = 1
	model.PrimaryPart = root

	local function limb(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local part =
			Build.part(model, name, Enum.PartType.Block, size * h, CFrame.new(offset * h), color)
		part.Anchored = false
		Build.weld(part, root)
		return part
	end

	limb("Torso", Vector3.new(2, 2, 1), Vector3.zero, npc.shirt)
	limb("LeftArm", Vector3.new(0.9, 2, 0.9), Vector3.new(-1.5, 0, 0), npc.skin)
	limb("RightArm", Vector3.new(0.9, 2, 0.9), Vector3.new(1.5, 0, 0), npc.skin)
	limb("LeftLeg", Vector3.new(0.95, 2, 0.95), Vector3.new(-0.5, -2, 0), npc.pants)
	limb("RightLeg", Vector3.new(0.95, 2, 0.95), Vector3.new(0.5, -2, 0), npc.pants)
	local head = Build.part(
		model,
		"Head",
		Enum.PartType.Ball,
		Vector3.one * 1.6 * h,
		CFrame.new(0, 1.85 * h, 0),
		npc.skin
	)
	head.Anchored = false
	Build.weld(head, root)
	-- Big friendly eyes.
	for _, side in { -1, 1 } do
		local eye = Build.part(
			model,
			"Eye",
			Enum.PartType.Ball,
			Vector3.new(0.22, 0.32, 0.12) * h,
			CFrame.new(Vector3.new(0.28 * side, 1.95, -0.74) * h),
			Color3.fromRGB(40, 30, 50)
		)
		eye.Anchored = false
		Build.weld(eye, head)
	end
	return model, root, head, 3 * h
end

-- The hat or hair piece, as parts welded to the head.
local function dress(model: Model, head: BasePart, npc: NpcData.Npc)
	local s = head.Size.Y / 1.2
	local function piece(
		name: string,
		shape: Enum.PartType,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?
	)
		local part = Build.part(
			model,
			name,
			shape,
			size * s,
			head.CFrame * (offset + offset.Position * (s - 1)),
			color,
			material
		)
		part.Anchored = false
		part.Massless = true
		Build.weld(part, head)
	end
	local flatDisc = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder lying flat
	local facing = CFrame.Angles(0, math.pi / 2, 0) -- a cylinder facing forward

	if npc.look == "bun" then
		piece(
			"Hair",
			Enum.PartType.Ball,
			Vector3.new(1.3, 0.9, 1.3),
			CFrame.new(0, 0.35, 0.08),
			npc.hair
		)
		piece("Bun", Enum.PartType.Ball, Vector3.one * 0.62, CFrame.new(0, 0.7, 0.42), npc.hair)
		piece(
			"Bow",
			Enum.PartType.Ball,
			Vector3.new(0.5, 0.3, 0.3),
			CFrame.new(0, 0.62, 0.68),
			npc.accent
		)
	elseif npc.look == "beard" then
		piece(
			"Hair",
			Enum.PartType.Ball,
			Vector3.new(1.32, 0.55, 1.3),
			CFrame.new(0, 0.12, 0.12),
			npc.hair
		)
		piece(
			"Beard",
			Enum.PartType.Ball,
			Vector3.new(0.95, 0.75, 0.55),
			CFrame.new(0, -0.42, -0.42),
			npc.hair
		)
		for _, side in { -1, 1 } do
			piece(
				"Glasses",
				Enum.PartType.Cylinder,
				Vector3.new(0.06, 0.36, 0.36),
				CFrame.new(0.24 * side, 0.08, -0.62) * facing,
				Color3.fromRGB(60, 50, 60)
			)
		end
	elseif npc.look == "goggles" then
		piece(
			"Hair",
			Enum.PartType.Ball,
			Vector3.new(1.3, 0.85, 1.3),
			CFrame.new(0, 0.33, 0.1),
			npc.hair
		)
		for _, side in { -1, 1 } do
			piece(
				"Goggle",
				Enum.PartType.Cylinder,
				Vector3.new(0.18, 0.42, 0.42),
				CFrame.new(0.25 * side, 0.4, -0.52) * CFrame.Angles(math.rad(-25), 0, 0) * facing,
				npc.accent,
				Enum.Material.Neon
			)
		end
	elseif npc.look == "helmet" then
		piece(
			"Hair",
			Enum.PartType.Ball,
			Vector3.new(1.3, 0.8, 1.3),
			CFrame.new(0, 0.2, 0.15),
			npc.hair
		)
		piece(
			"Helmet",
			Enum.PartType.Ball,
			Vector3.new(1.4, 1, 1.4),
			CFrame.new(0, 0.38, 0),
			npc.accent
		)
		piece(
			"Brim",
			Enum.PartType.Cylinder,
			Vector3.new(0.1, 1.6, 1.6),
			CFrame.new(0, 0.2, 0) * flatDisc,
			npc.accent
		)
	elseif npc.look == "ranger" then
		piece(
			"Hair",
			Enum.PartType.Ball,
			Vector3.new(1.28, 0.6, 1.28),
			CFrame.new(0, 0.2, 0.12),
			npc.hair
		)
		piece(
			"Brim",
			Enum.PartType.Cylinder,
			Vector3.new(0.1, 2.1, 2.1),
			CFrame.new(0, 0.48, 0) * flatDisc,
			npc.accent
		)
		piece(
			"Crown",
			Enum.PartType.Cylinder,
			Vector3.new(0.62, 1.05, 1.05),
			CFrame.new(0, 0.82, 0) * flatDisc,
			npc.accent
		)
		piece(
			"Band",
			Enum.PartType.Cylinder,
			Vector3.new(0.16, 1.08, 1.08),
			CFrame.new(0, 0.6, 0) * flatDisc,
			Color3.fromRGB(90, 140, 70)
		)
	else -- "cap"
		piece(
			"Hair",
			Enum.PartType.Ball,
			Vector3.new(1.3, 0.8, 1.3),
			CFrame.new(0, 0.25, 0.15),
			npc.hair
		)
		piece(
			"Cap",
			Enum.PartType.Ball,
			Vector3.new(1.32, 0.8, 1.32),
			CFrame.new(0, 0.42, 0),
			npc.accent
		)
		piece(
			"Visor",
			Enum.PartType.Block,
			Vector3.new(0.9, 0.08, 0.6),
			CFrame.new(0, 0.3, -0.7),
			npc.accent
		)
		piece(
			"Pom",
			Enum.PartType.Ball,
			Vector3.one * 0.32,
			CFrame.new(0, 0.85, 0),
			Color3.fromRGB(255, 255, 255)
		)
	end
end

local function nameTag(head: BasePart, npc: NpcData.Npc)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(220, 54)
	gui.MaxDistance = 70
	gui.LightInfluence = 0
	-- Above the head along the NPC's own up (the planet is round).
	local point = Instance.new("Attachment")
	point.Name = "NameTagPoint"
	point.Position = Vector3.new(0, head.Size.Y * 0.5 + 1.6, 0)
	point.Parent = head
	gui.Adornee = point

	local name = Instance.new("TextLabel")
	name.Name = "NpcName"
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0.6, 0)
	name.Font = Enum.Font.FredokaOne
	name.TextScaled = true
	name.Text = npc.name
	name.TextColor3 = Color3.fromRGB(255, 255, 255)
	name.TextStrokeColor3 = npc.accent:Lerp(Color3.new(0, 0, 0), 0.55)
	name.TextStrokeTransparency = 0
	name.Parent = gui

	local role = Instance.new("TextLabel")
	role.Name = "Role"
	role.BackgroundTransparency = 1
	role.Position = UDim2.fromScale(0, 0.6)
	role.Size = UDim2.new(1, 0, 0.36, 0)
	role.Font = Enum.Font.GothamBold
	role.TextScaled = true
	role.Text = npc.role
	role.TextColor3 = npc.accent:Lerp(Color3.new(1, 1, 1), 0.45)
	role.TextStrokeTransparency = 0.4
	role.Parent = gui

	gui.Parent = head
end

-- Builds the NPC. Returns the model (PrimaryPart = the anchored root) and
-- how high the root sits above the ground.
function NpcBuilder.build(npc: NpcData.Npc): (Model, number)
	local model: Model
	local root: BasePart
	local head: BasePart
	local rootHeight: number

	local rig = makeRig(npc)
	local rigHumanoid = if rig then rig:FindFirstChildOfClass("Humanoid") else nil
	local rigRoot = if rigHumanoid then rigHumanoid.RootPart else nil
	local rigHead = if rig then rig:FindFirstChild("Head") else nil
	if rig and rigHumanoid and rigRoot and rigHead and rigHead:IsA("BasePart") then
		model = rig
		root = rigRoot
		head = rigHead
		rootHeight = rigHumanoid.HipHeight + rigRoot.Size.Y / 2
		rigHumanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		rigHumanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		rigHumanoid.BreakJointsOnDeath = false
		for _, child in rig:GetChildren() do
			-- No catalog clothes or accessories, just in case.
			if child:IsA("Accessory") or child:IsA("Clothing") then
				child:Destroy()
			end
		end
	else
		if rig then
			rig:Destroy()
		end
		model, root, head, rootHeight = simpleCharacter(npc)
	end

	model.Name = npc.name
	model.PrimaryPart = root
	root.Anchored = true
	dress(model, head, npc)
	nameTag(head, npc)
	return model, rootHeight
end

-- Plays the idle animation (needs the model in the Workspace).
function NpcBuilder.startIdle(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		local created = Instance.new("Animator")
		created.Parent = humanoid
		animator = created
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = IDLE_ANIMATION
	local ok, track = pcall(function(): AnimationTrack
		return (animator :: Animator):LoadAnimation(animation)
	end)
	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Idle
		track:Play(0.2, 1, 0.8 + math.random() * 0.3)
	end
end

return NpcBuilder
