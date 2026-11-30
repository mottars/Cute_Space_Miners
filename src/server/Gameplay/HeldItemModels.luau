--!strict
-- Little part models for the item a character holds in the right hand: a
-- pickaxe with a head coloured by tier, hammers, a bucket, a lantern...
-- Built on the server, so every player sees what the others hold.
--
-- Models are built in "grip space": the fist is at the origin and the
-- handle points along -Z (forward). `attach` welds them to the hand.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))

local HeldItemModels = {}

local WOOD = Color3.fromRGB(150, 100, 60)
local DARK_WOOD = Color3.fromRGB(110, 72, 44)
local METAL = Color3.fromRGB(175, 180, 195)
local WHITE = Color3.fromRGB(250, 250, 255)

-- Pickaxe and drill colours by mining tier.
local TIER_COLORS: { [number]: Color3 } = {
	[1] = Color3.fromRGB(150, 150, 160), -- stone
	[2] = Color3.fromRGB(215, 135, 60), -- bronze
	[3] = Color3.fromRGB(255, 205, 70), -- electric drill
	[4] = Color3.fromRGB(255, 90, 140), -- laser
	[5] = Color3.fromRGB(190, 110, 255), -- plasma
	[6] = Color3.fromRGB(70, 220, 210), -- high-pressure extractor
	[7] = Color3.fromRGB(120, 70, 255), -- gravitational collector
}

-- The hand holds the handle: tilt it a little upward so the head sits in
-- front of the character.
local GRIP_TILT = CFrame.Angles(math.rad(25), 0, 0)
-- Roblox cylinders run along X; this turns them to run along -Z.
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0)

local function addPart(
	model: Model,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Parent = model
	return part
end

local function handle(model: Model, length: number, thickness: number, color: Color3)
	-- The fist holds it near one end; most of it sticks out forward.
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(length, thickness, thickness),
		CFrame.new(0, 0, -length / 2 + 0.4) * ALONG_Z,
		color,
		Enum.Material.Wood
	)
end

local function pickaxe(model: Model, headColor: Color3)
	handle(model, 3.2, 0.32, WOOD)
	local tip = -2.75
	addPart(
		model,
		Enum.PartType.Block,
		Vector3.new(0.45, 2.3, 0.45),
		CFrame.new(0, 0, tip),
		headColor,
		Enum.Material.Slate
	)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.one * 0.55,
		CFrame.new(0, 1.15, tip),
		headColor,
		Enum.Material.Slate
	)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.one * 0.55,
		CFrame.new(0, -1.15, tip),
		headColor,
		Enum.Material.Slate
	)
end

local function drill(model: Model, color: Color3, glow: boolean)
	addPart(
		model,
		Enum.PartType.Block,
		Vector3.new(0.8, 0.9, 1.6),
		CFrame.new(0, 0.25, -0.6),
		color,
		Enum.Material.SmoothPlastic
	)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(1.4, 0.45, 0.45),
		CFrame.new(0, 0.25, -2) * ALONG_Z,
		METAL,
		Enum.Material.Metal
	)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.one * 0.5,
		CFrame.new(0, 0.25, -2.75),
		if glow then color else METAL,
		if glow then Enum.Material.Neon else Enum.Material.Metal
	)
end

local function hammer(model: Model, handleColor: Color3, headColor: Color3, material: Enum.Material)
	handle(model, 3, 0.35, handleColor)
	addPart(
		model,
		Enum.PartType.Block,
		Vector3.new(0.9, 0.9, 1.4),
		CFrame.new(0, 0, -2.6) * CFrame.Angles(math.rad(90), 0, 0),
		headColor,
		material
	)
end

local function rod(model: Model, color: Color3, tipColor: Color3)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(3, 0.3, 0.3),
		CFrame.new(0, 0, -1.1) * ALONG_Z,
		color,
		Enum.Material.Metal
	)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.one * 0.6,
		CFrame.new(0, 0, -2.6),
		tipColor,
		Enum.Material.Neon
	)
end

local function blaster(model: Model, color: Color3, glowColor: Color3)
	addPart(
		model,
		Enum.PartType.Block,
		Vector3.new(0.5, 0.7, 1.6),
		CFrame.new(0, 0.3, -0.5),
		color,
		Enum.Material.SmoothPlastic
	)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(1, 0.35, 0.35),
		CFrame.new(0, 0.4, -1.7) * ALONG_Z,
		METAL,
		Enum.Material.Metal
	)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.one * 0.4,
		CFrame.new(0, 0.4, -2.2),
		glowColor,
		Enum.Material.Neon
	)
end

local function spear(model: Model, color: Color3, tipColor: Color3)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(5, 0.28, 0.28),
		CFrame.new(0, 0, -1.6) * ALONG_Z,
		color,
		Enum.Material.Metal
	)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.new(0.5, 0.5, 1.2),
		CFrame.new(0, 0, -4.2),
		tipColor,
		Enum.Material.Neon
	)
end

local function bucket(model: Model, color: Color3)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(1.1, 1.2, 1.2),
		CFrame.new(0, -0.9, -0.4) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.Material.Sand
	)
	addPart(
		model,
		Enum.PartType.Block,
		Vector3.new(0.12, 0.9, 0.12),
		CFrame.new(0, -0.15, -0.4),
		DARK_WOOD
	)
end

local function lantern(model: Model)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(1.3, 0.5, 0.5),
		CFrame.new(0, 0.1, -0.6) * ALONG_Z,
		Color3.fromRGB(90, 140, 255),
		Enum.Material.SmoothPlastic
	)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(0.2, 0.62, 0.62),
		CFrame.new(0, 0.1, -1.3) * ALONG_Z,
		Color3.fromRGB(255, 240, 170),
		Enum.Material.Neon
	)
end

local function scanner(model: Model)
	addPart(
		model,
		Enum.PartType.Block,
		Vector3.new(1, 0.25, 1.4),
		CFrame.new(0, 0.3, -0.7),
		Color3.fromRGB(80, 90, 120)
	)
	addPart(
		model,
		Enum.PartType.Block,
		Vector3.new(0.8, 0.05, 0.9),
		CFrame.new(0, 0.44, -0.75),
		Color3.fromRGB(90, 255, 200),
		Enum.Material.Neon
	)
end

local function bandage(model: Model)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(0.7, 0.8, 0.8),
		CFrame.new(0, 0.2, -0.5) * CFrame.Angles(0, 0, math.rad(90)),
		WHITE,
		Enum.Material.Fabric
	)
end

local function sapling(model: Model)
	addPart(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(0.7, 0.8, 0.8),
		CFrame.new(0, 0.1, -0.5) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(200, 110, 80),
		Enum.Material.Sand
	)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.one * 0.8,
		CFrame.new(0, 0.85, -0.5),
		Color3.fromRGB(110, 220, 100),
		Enum.Material.Grass
	)
end

local function blob(model: Model, color: Color3)
	addPart(
		model,
		Enum.PartType.Ball,
		Vector3.one * 0.8,
		CFrame.new(0, 0.2, -0.5),
		color,
		Enum.Material.SmoothPlastic
	)
end

local SPECIFIC: { [string]: (Model) -> () } = {
	marreta_madeira = function(model)
		hammer(model, WOOD, Color3.fromRGB(190, 135, 85), Enum.Material.Wood)
	end,
	martelo_bronze = function(model)
		hammer(model, WOOD, TIER_COLORS[2], Enum.Material.Metal)
	end,
	bastao_eletrico = function(model)
		rod(model, Color3.fromRGB(90, 90, 110), Color3.fromRGB(120, 220, 255))
	end,
	blaster_ions = function(model)
		blaster(model, Color3.fromRGB(230, 230, 245), Color3.fromRGB(120, 80, 255))
	end,
	canhao_plasma = function(model)
		blaster(model, Color3.fromRGB(80, 60, 120), Color3.fromRGB(255, 120, 230))
	end,
	laser_diamante = function(model)
		blaster(model, Color3.fromRGB(210, 240, 255), Color3.fromRGB(150, 255, 255))
	end,
	lanca_gravitacional = function(model)
		spear(model, Color3.fromRGB(70, 50, 110), Color3.fromRGB(160, 100, 255))
	end,
	balde = function(model)
		bucket(model, GameData.colorOf("argila"))
	end,
	lanterna = lantern,
	scanner = scanner,
	sonda_solar = function(model)
		blob(model, Color3.fromRGB(255, 200, 80))
	end,
	bandagem = bandage,
	muda = sapling,
	tanque_oxigenio = function(model)
		addPart(
			model,
			Enum.PartType.Cylinder,
			Vector3.new(1.2, 0.6, 0.6),
			CFrame.new(0, 0.2, -0.6) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(140, 220, 255),
			Enum.Material.Metal
		)
	end,
	fruta = function(model)
		blob(model, GameData.colorOf("fruta"))
	end,
}

-- True when this id shows a model in the hand.
function HeldItemModels.hasModel(id: string): boolean
	if SPECIFIC[id] or GameData.miningTier(id) > 0 then
		return true
	end
	local item = GameData.items[id]
	return item ~= nil and (item.category == "arma" or item.category == "consumivel")
end

-- Builds the model for an item, or nil when the item is not held in the
-- hand (materials, suits, rockets...). The jetpack is worn, not held.
function HeldItemModels.build(id: string): Model?
	if id == "jetpack" or not HeldItemModels.hasModel(id) then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Held_" .. id
	model:SetAttribute("ItemId", id)

	local specific = SPECIFIC[id]
	local tier = GameData.miningTier(id)
	if specific then
		specific(model)
	elseif tier > 0 then
		local color = TIER_COLORS[math.clamp(tier, 1, 7)]
		if tier <= 2 then
			pickaxe(model, color)
		else
			drill(model, color, tier >= 4)
		end
	else
		local item = GameData.items[id]
		if item and item.category == "arma" then
			hammer(model, WOOD, GameData.colorOf(id), Enum.Material.Metal)
		else
			blob(model, GameData.colorOf(id))
		end
	end
	return model
end

-- The hand part of a character: RightHand (R15) or Right Arm (R6).
function HeldItemModels.findHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

-- Welds a model built by `build` to the hand.
function HeldItemModels.attach(model: Model, hand: BasePart)
	local grip = CFrame.new(0, -hand.Size.Y / 2, 0) * GRIP_TILT
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local offset = grip * child.CFrame
			child.CFrame = hand.CFrame * offset
			local weld = Instance.new("Weld")
			weld.Name = "HoldWeld"
			weld.Part0 = hand
			weld.Part1 = child
			weld.C0 = offset
			weld.C1 = CFrame.identity
			weld.Parent = child
		end
	end
end

return HeldItemModels
