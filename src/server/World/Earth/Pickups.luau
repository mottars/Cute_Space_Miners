--!strict
-- Things lying around that players pick up: sticks (galho) under trees,
-- pebbles (pedregulho) on the ground, tall golden grass (fibra) and star
-- fruit (fruta) hanging on fruit trees. Each one is a Model tagged Pickup
-- with Resource and Count; Gameplay adds the prompt and brings it back
-- after a while.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local Heightmap = require(script.Parent:WaitForChild("Heightmap"))
local Layout = require(script.Parent:WaitForChild("Layout"))
local Palette = require(script.Parent:WaitForChild("Palette"))
local Parts = require(script.Parent:WaitForChild("Parts"))
local Placement = require(script.Parent:WaitForChild("Placement"))

local Pickups = {}

local rgb = Palette.rgb
local LIE_DOWN = CFrame.Angles(0, 0, math.pi / 2) -- turns a cylinder's axis flat

-- Pickups do not trip anyone, but rays still find them.
local function light<T>(part: T): T
	local basePart = part :: any
	basePart.CanCollide = false
	basePart.CanTouch = false
	basePart.CastShadow = false
	return part
end

local function finish(
	parent: Instance,
	model: Model,
	primary: BasePart,
	resource: string,
	count: number
): Model
	model.PrimaryPart = primary
	model:SetAttribute("Resource", resource)
	model:SetAttribute("Count", count)
	CollectionService:AddTag(model, Tags.Pickup)
	model.Parent = parent
	return model
end

-- A fallen stick with a twig and a leaf. `base` stands on the ground.
function Pickups.stick(parent: Instance, base: CFrame, rng: Random): Model
	local model = Parts.model(nil, "Galho")
	local spot = base * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
	local stick = Parts.cylinder(
		model,
		"Stick",
		3.4,
		0.4,
		spot * CFrame.new(0, 0.2, 0) * LIE_DOWN,
		Palette.TRUNK,
		Enum.Material.Wood
	)
	light(stick)
	light(
		Parts.cylinder(
			model,
			"Twig",
			1.3,
			0.22,
			spot * CFrame.new(0.5, 0.25, -0.45) * CFrame.Angles(0, 0.7, 0) * LIE_DOWN,
			Palette.TRUNK,
			Enum.Material.Wood
		)
	)
	light(Parts.ball(model, "Leaf", 0.55, spot * CFrame.new(1.2, 0.35, -0.8), rgb(130, 220, 120)))
	return finish(parent, model, stick, "galho", 1)
end

-- A couple of smooth pebbles.
function Pickups.pebble(parent: Instance, base: CFrame, rng: Random): Model
	local model = Parts.model(nil, "Pedregulho")
	local color = Palette.ROCKS[rng:NextInteger(1, #Palette.ROCKS)]
	local main =
		Parts.ball(model, "Pebble", 1.1, base * CFrame.new(0, 0.4, 0), color, Enum.Material.Slate)
	light(main)
	light(
		Parts.ball(
			model,
			"Pebble",
			0.75,
			base * CFrame.new(0.75, 0.25, 0.35),
			color:Lerp(Color3.new(1, 1, 1), 0.2)
		)
	)
	return finish(parent, model, main, "pedregulho", 1)
end

-- A tuft of tall golden grass with seed heads.
function Pickups.fiber(parent: Instance, base: CFrame, rng: Random): Model
	local model = Parts.model(nil, "Fibra")
	local stem = rgb(196, 226, 110)
	local root =
		Parts.block(model, "Tuft", Vector3.new(0.9, 0.5, 0.9), base * CFrame.new(0, 0.2, 0), stem)
	light(root)
	for index = 0, 4 do
		local angle = index / 5 * 2 * math.pi + rng:NextNumber(-0.3, 0.3)
		local height = rng:NextNumber(2.6, 3.4)
		local lean = CFrame.Angles(0, angle, 0) * CFrame.Angles(0.28, 0, 0)
		light(
			Parts.block(
				model,
				"Blade",
				Vector3.new(0.18, height, 0.3),
				base * lean * CFrame.new(0, height / 2, 0),
				stem
			)
		)
		light(
			Parts.ball(
				model,
				"Seeds",
				0.45,
				base * lean * CFrame.new(0, height, 0),
				rgb(255, 214, 110)
			)
		)
	end
	return finish(parent, model, root, "fibra", 1)
end

-- A star fruit hanging at `at` (UpVector = up).
function Pickups.fruit(parent: Instance, at: CFrame): Model
	local model = Parts.model(nil, "Fruta")
	local fruit = Parts.ball(model, "Fruit", 1.1, at, rgb(255, 214, 70))
	light(fruit)
	-- Five little ridges make it look like a star.
	for index = 0, 4 do
		light(
			Parts.block(
				model,
				"Ridge",
				Vector3.new(0.22, 1.05, 0.5),
				at * CFrame.Angles(0, index / 5 * 2 * math.pi, 0) * CFrame.new(0, 0, -0.4),
				rgb(255, 190, 60)
			)
		)
	end
	light(
		Parts.block(
			model,
			"Stem",
			Vector3.new(0.15, 0.45, 0.15),
			at * CFrame.new(0, 0.65, 0),
			rgb(110, 170, 80)
		)
	)
	return finish(parent, model, fruit, "fruta", 1)
end

-- Sticks under trees, pebbles and fiber all over, with plenty of each a
-- short walk from the village. `trees` are the CFrames of trees' bases.
function Pickups.scatter(parent: Instance, rng: Random, trees: { CFrame })
	local village = Layout.VILLAGE
	local nearCos = math.cos(170 / Layout.SEA_RADIUS)

	local sticks = 0
	for _, tree in trees do
		local up = tree.UpVector
		local near = up:Dot(village) > nearCos
		if sticks < 110 and rng:NextNumber() < (if near then 1 else 0.3) then
			local direction = Placement.near(rng, up, 2.6, 4.2)
			if not Heightmap.isWet(direction) and Placement.isFree(direction, 1.5) then
				local ground = Placement.ground(direction)
				if ground.waterDepth == 0 and Placement.isClear(ground.position, 1.2) then
					Placement.reserve(ground.position, 1.2)
					Pickups.stick(parent, Placement.standing(ground, 0, 1, 0.1), rng)
					sticks += 1
				end
			end
		end
	end

	local dryLand = {
		meadow = true,
		forest = true,
		valley = true,
		beach = true,
		mountain = true,
		desert = true,
	}
	local grassy = { meadow = true, forest = true, valley = true }
	local function spread(
		count: number,
		biomes: { [string]: boolean },
		near: boolean,
		build: (Placement.Ground) -> ()
	)
		Placement.scatter(rng, {
			count = count,
			biomes = biomes,
			around = if near then village else nil,
			radius = if near then 175 else nil,
			minRadius = if near then 22 else nil,
			maxSlope = 35,
			spacing = 2.5,
			margin = 1.5,
		}, function(ground: Placement.Ground)
			build(ground)
		end)
	end
	local function pebble(ground: Placement.Ground)
		Pickups.pebble(
			parent,
			Placement.standing(ground, rng:NextNumber(0, 2 * math.pi), 1, 0.15),
			rng
		)
	end
	local function fiber(ground: Placement.Ground)
		Pickups.fiber(
			parent,
			Placement.standing(ground, rng:NextNumber(0, 2 * math.pi), 0.5, 0.1),
			rng
		)
	end
	spread(36, dryLand, true, pebble)
	spread(50, dryLand, false, pebble)
	spread(30, grassy, true, fiber)
	spread(45, grassy, false, fiber)
	-- Sticks for trees far from everything are rarer; make sure the
	-- village always has enough.
	if sticks < 30 then
		spread(30 - sticks, grassy, true, function(ground: Placement.Ground)
			Pickups.stick(parent, Placement.standing(ground, 0, 1, 0.1), rng)
		end)
	end
end

return Pickups
