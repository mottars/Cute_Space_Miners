--!strict
-- Things the story leaves on the ground: alien scrap to pick up (tag
-- Pickup), scrap piles and Astralita crystals to mine (tag OreNode) and
-- rubble around the drill hole.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Tags = require(Shared:WaitForChild("Tags"))

local Build = require(script.Parent:WaitForChild("Build"))

local SCRAP_LIFETIME = 180 -- seconds a dropped scrap waits to be picked up
local PILE_AMOUNT = 6 -- hits to mine a scrap pile
local CRYSTAL_AMOUNT = 4 -- hits to mine an Astralita crystal

local SCRAP_COLOR = Color3.fromRGB(178, 166, 214)
local SCRAP_GLOW = Color3.fromRGB(196, 92, 255)
local ROCK_COLORS = {
	Color3.fromRGB(128, 104, 86),
	Color3.fromRGB(110, 96, 90),
	Color3.fromRGB(150, 124, 98),
}

local Props = {}

-- A part of a prop, placed relative to its base CFrame.
type Piece = { offset: CFrame, size: Vector3 }

-- A loose piece of drone scrap: one part (works with any pickup code) that
-- glows a little so kids can find it. Disappears if nobody takes it.
function Props.scrap(ground: Vector3, up: Vector3, parent: Instance): BasePart
	local spin = CFrame.Angles(math.random() * math.pi * 2, 0, 0)
	local part = Build.part(
		parent,
		"SucataAlien",
		Enum.PartType.Cylinder,
		Vector3.new(0.6, 1.9, 1.9),
		Build.alongX(ground + up * 0.4, up) * spin,
		SCRAP_COLOR,
		Enum.Material.DiamondPlate
	)
	part.CanQuery = true
	Build.light(part, SCRAP_GLOW, 7, 1.2)
	Build.particles(part, "Glint", {
		color = ColorSequence.new(Color3.fromRGB(230, 190, 255)),
		size = Build.numbers({ 0.4, 0 }),
		lifetime = NumberRange.new(0.6, 1),
		rate = 3,
		speed = NumberRange.new(1, 2),
		spread = 60,
		lightEmission = 1,
		direction = Enum.NormalId.Right,
	})
	part:SetAttribute("Resource", "sucata_alien")
	part:SetAttribute("Count", 1)
	part:SetAttribute("NoRespawn", true) -- picked up once, never comes back
	CollectionService:AddTag(part, Tags.Pickup)
	task.delay(SCRAP_LIFETIME, function()
		if part.Parent then
			part:Destroy()
		end
	end)
	return part
end

local function oreNode(model: Model, resource: string, amount: number)
	model:SetAttribute("Resource", resource)
	model:SetAttribute("Amount", amount)
	model:SetAttribute("MaxAmount", amount)
	CollectionService:AddTag(model, Tags.OreNode)
end

-- A pile of robot pieces to mine for more scrap (after the robot falls).
function Props.scrapPile(ground: Vector3, up: Vector3, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "PilhaDeSucata"
	local base = Build.alongX(ground, up) * CFrame.Angles(math.random() * math.pi * 2, 0, 0)
	-- `base` has X along "up": offsets are (up, side, side).
	local main = Build.part(
		model,
		"Pile",
		Enum.PartType.Ball,
		Vector3.one * 4.4,
		base * CFrame.new(0.6, 0, 0),
		SCRAP_COLOR,
		Enum.Material.DiamondPlate
	)
	main.CanCollide = true
	main.CanQuery = true
	model.PrimaryPart = main
	local pieces: { Piece } = {
		{
			offset = CFrame.new(1.6, 1.8, 0.6) * CFrame.Angles(0.4, 0.3, 0.2),
			size = Vector3.new(2.4, 1.2, 2),
		},
		{
			offset = CFrame.new(1.4, -1.6, -1) * CFrame.Angles(-0.3, 0.6, 0),
			size = Vector3.new(1.8, 2.2, 1.2),
		},
		{
			offset = CFrame.new(2.6, 0.2, -0.4) * CFrame.Angles(0.8, 0, 0.5),
			size = Vector3.new(1.4, 1.4, 2.6),
		},
	}
	for index, piece in pieces do
		local block = Build.part(
			model,
			"Piece" .. index,
			Enum.PartType.Block,
			piece.size,
			base * piece.offset,
			Color3.fromRGB(150, 140, 186),
			Enum.Material.Metal
		)
		block.CanQuery = true
	end
	local glow = Build.part(
		model,
		"Glow",
		Enum.PartType.Ball,
		Vector3.one * 0.9,
		base * CFrame.new(2.7, 0.9, 0.9),
		SCRAP_GLOW,
		Enum.Material.Neon
	)
	Build.light(glow, SCRAP_GLOW, 9, 1)
	oreNode(model, "sucata_alien", PILE_AMOUNT)
	model.Parent = parent
	return model
end

-- A glowing Astralita crystal cluster in the drill hole.
function Props.astralita(ground: Vector3, up: Vector3, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "CristalDeAstralita"
	local color = GameData.colorOf("astralita")
	local base = Build.alongX(ground, up) * CFrame.Angles(math.random() * math.pi * 2, 0, 0)
	local shards: { Piece } = {
		{ offset = CFrame.new(1.6, 0, 0), size = Vector3.new(4, 1.4, 1.4) },
		{
			offset = CFrame.new(1.1, 0.7, 0.4) * CFrame.Angles(0, 0, 0.5),
			size = Vector3.new(2.8, 1, 1),
		},
		{
			offset = CFrame.new(1, -0.6, -0.5) * CFrame.Angles(0.3, -0.4, -0.6),
			size = Vector3.new(2.4, 0.9, 0.9),
		},
	}
	for index, shard in shards do
		local part = Build.part(
			model,
			"Shard" .. index,
			Enum.PartType.Block,
			shard.size,
			base * shard.offset * CFrame.Angles(math.pi / 4, 0, 0),
			color,
			Enum.Material.Neon
		)
		part.CanQuery = true
		if index == 1 then
			part.CanCollide = true
			model.PrimaryPart = part
			Build.light(part, color, 12, 1.5)
		end
	end
	oreNode(model, "astralita", CRYSTAL_AMOUNT)
	model.Parent = parent
	return model
end

-- Broken rocks around the drill hole (decoration).
function Props.rubble(center: Vector3, up: Vector3, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Entulho"
	local first = if math.abs(up.Y) < 0.9
		then up:Cross(Vector3.yAxis).Unit
		else up:Cross(Vector3.xAxis).Unit
	local second = up:Cross(first)
	for index = 1, 14 do
		local angle = index / 14 * math.pi * 2 + math.random() * 0.3
		local distance = 7 + math.random() * 5
		local size = 1.6 + math.random() * 2.4
		local position = center
			+ (first * math.cos(angle) + second * math.sin(angle)) * distance
			+ up * (size * 0.2)
		Build.part(
			model,
			"Rock" .. index,
			Enum.PartType.Ball,
			Vector3.one * size,
			CFrame.new(position),
			ROCK_COLORS[(index % #ROCK_COLORS) + 1],
			Enum.Material.Slate
		)
	end
	model.Parent = parent
	return model
end

return Props
