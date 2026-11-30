--!strict
-- A sapling planted with a "muda" that grows into a cute tree over about
-- two minutes. When grown it is tagged Tree (attribute Felled = false), like
-- the trees of the world, so the forest really grows back.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local Planting = {}

local GROW_SECONDS = 120
local GROW_STEPS = 24
local START_SCALE = 0.15

local TRUNK = Color3.fromRGB(150, 100, 62)
local LEAVES = {
	Color3.fromRGB(120, 215, 95),
	Color3.fromRGB(95, 195, 110),
	Color3.fromRGB(150, 230, 110),
}
local FRUIT = Color3.fromRGB(255, 170, 60)

local function addPart(
	model: Model,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Parent = model
	return part
end

-- A full-size tree around the origin, its base at Y = 0.
local function buildTree(): Model
	local model = Instance.new("Model")
	model.Name = "PlantedTree"
	addPart(
		model,
		"Trunk",
		Enum.PartType.Cylinder,
		Vector3.new(9, 1.6, 1.6),
		CFrame.new(0, 4.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		TRUNK,
		Enum.Material.Wood
	)
	addPart(
		model,
		"Crown",
		Enum.PartType.Ball,
		Vector3.one * 8,
		CFrame.new(0, 10, 0),
		LEAVES[1],
		Enum.Material.Grass
	)
	addPart(
		model,
		"Crown",
		Enum.PartType.Ball,
		Vector3.one * 5.5,
		CFrame.new(2.8, 8.6, 1),
		LEAVES[2],
		Enum.Material.Grass
	)
	addPart(
		model,
		"Crown",
		Enum.PartType.Ball,
		Vector3.one * 5,
		CFrame.new(-2.6, 8.8, -1.2),
		LEAVES[3],
		Enum.Material.Grass
	)
	for index = 0, 2 do
		local angle = math.rad(index * 120 + 30)
		addPart(
			model,
			"Fruit",
			Enum.PartType.Ball,
			Vector3.one * 0.9,
			CFrame.new(math.cos(angle) * 3.6, 8.2, math.sin(angle) * 3.6),
			FRUIT,
			Enum.Material.SmoothPlastic
		)
	end
	model.WorldPivot = CFrame.identity
	return model
end

-- Plants a sapling standing at `cframe` (its UpVector away from the planet)
-- and grows it. `onGrown` runs once the tree is full size.
function Planting.plant(cframe: CFrame, parent: Instance, onGrown: ((Model) -> ())?): Model
	local tree = buildTree()
	tree:ScaleTo(START_SCALE)
	tree:PivotTo(cframe)
	tree.Parent = parent

	task.spawn(function()
		for step = 1, GROW_STEPS do
			task.wait(GROW_SECONDS / GROW_STEPS)
			if tree.Parent == nil then
				return
			end
			tree:ScaleTo(START_SCALE + (1 - START_SCALE) * step / GROW_STEPS)
		end
		-- Grown: the trunk becomes solid and it joins the forest.
		local trunk = tree:FindFirstChild("Trunk")
		if trunk and trunk:IsA("BasePart") then
			trunk.CanCollide = true
		end
		tree:SetAttribute("Felled", false)
		CollectionService:AddTag(tree, Tags.Tree)
		if onGrown then
			onGrown(tree)
		end
	end)
	return tree
end

return Planting
