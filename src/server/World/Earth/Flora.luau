--!strict
-- Cute plants and small things, built from parts. Every builder takes the
-- parent, a base CFrame standing on the ground (its UpVector is "up";
-- already sunk a little into the ground) and a Random.
--
-- Trees are Models tagged Tree with attributes Felled = false and Species,
-- PrimaryPart = the trunk. Trunks and big rocks collide; leaves, flowers
-- and small things do not.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local Palette = require(script.Parent:WaitForChild("Palette"))
local Parts = require(script.Parent:WaitForChild("Parts"))

local Flora = {}

local rgb = Palette.rgb
local WHITE = Color3.new(1, 1, 1)

local function pick<T>(rng: Random, list: { T }): T
	return list[rng:NextInteger(1, #list)]
end
Flora.pick = pick

local function tree(parent: Instance, species: string): Model
	local model = Instance.new("Model")
	model.Name = "Arvore"
	model:SetAttribute("Species", species)
	model:SetAttribute("Felled", false)
	model.Parent = parent
	return model
end

local function finishTree(model: Model, trunk: BasePart): Model
	model.PrimaryPart = trunk
	CollectionService:AddTag(model, Tags.Tree)
	return model
end

-- A round, candy-coloured broadleaf tree.
function Flora.candyTree(parent: Instance, base: CFrame, rng: Random, colors: { Color3 }?): Model
	local model = tree(parent, "arvore_doce")
	local trunkHeight = rng:NextNumber(5, 8)
	local trunk = Parts.cylinder(
		model,
		"Trunk",
		trunkHeight + 1.5,
		rng:NextNumber(1.3, 1.8),
		base * CFrame.new(0, (trunkHeight - 1.5) / 2, 0),
		Palette.TRUNK,
		Enum.Material.Wood
	)
	Parts.quiet(trunk)
	local leafColor = pick(rng, colors or Palette.LEAVES)
	local crown = rng:NextNumber(6.5, 9)
	local top = Parts.ball(
		model,
		"Leaves",
		crown,
		base * CFrame.new(0, trunkHeight + crown * 0.3, 0),
		leafColor
	)
	Parts.soft(top).CastShadow = true
	for side = -1, 1, 2 do
		local puff = crown * rng:NextNumber(0.5, 0.66)
		local leaves = Parts.ball(
			model,
			"Leaves",
			puff,
			base
				* CFrame.new(side * crown * 0.42, trunkHeight + crown * 0.08, rng:NextNumber(-1, 1)),
			leafColor:Lerp(WHITE, 0.15)
		)
		Parts.soft(leaves).CastShadow = true
	end
	return finishTree(model, trunk)
end

-- A tiered pine; snowy ones have white tips.
function Flora.pine(parent: Instance, base: CFrame, rng: Random, snowy: boolean): Model
	local model = tree(parent, if snowy then "pinheiro_nevado" else "pinheiro")
	local scale = rng:NextNumber(0.85, 1.3)
	local trunk = Parts.cylinder(
		model,
		"Trunk",
		4.5 * scale,
		1.2 * scale,
		base * CFrame.new(0, 1.2 * scale, 0),
		Palette.DARK_TRUNK,
		Enum.Material.Wood
	)
	Parts.quiet(trunk)
	local green = pick(rng, Palette.PINE)
	local tiers = { { 7.4, 3.6 }, { 5.6, 5.9 }, { 3.8, 8.1 } }
	for index, tier in tiers do
		local color = if snowy
			then green:Lerp(WHITE, 0.35 + index * 0.12)
			else green:Lerp(WHITE, index * 0.05)
		local disc = Parts.cylinder(
			model,
			"Leaves",
			2.6 * scale,
			tier[1] * scale,
			base * CFrame.new(0, tier[2] * scale, 0),
			color
		)
		Parts.soft(disc).CastShadow = true
	end
	local tip = Parts.ball(
		model,
		"Leaves",
		2 * scale,
		base * CFrame.new(0, 9.7 * scale, 0),
		if snowy then WHITE else green:Lerp(WHITE, 0.2)
	)
	Parts.soft(tip)
	return finishTree(model, trunk)
end

-- A leaning palm with drooping leaves and coconuts.
function Flora.palm(parent: Instance, base: CFrame, rng: Random): Model
	local model = tree(parent, "coqueiro")
	local lean = rng:NextNumber(0.08, 0.16)
	local cursor = base * CFrame.new(0, -1, 0)
	local trunk: BasePart? = nil
	for segment = 1, 3 do
		local length = rng:NextNumber(3, 3.8)
		local diameter = 1.4 - segment * 0.12
		cursor = cursor * CFrame.Angles(0, 0, lean)
		local piece = Parts.cylinder(
			model,
			if segment == 1 then "Trunk" else "TrunkTop",
			length + 0.4,
			diameter,
			cursor * CFrame.new(0, length / 2, 0),
			Palette.PALM_TRUNK,
			Enum.Material.Wood
		)
		Parts.quiet(piece)
		if segment == 1 then
			trunk = piece
		end
		cursor = cursor * CFrame.new(0, length, 0)
	end
	local leafColor = pick(rng, Palette.GREEN_LEAVES)
	local leaves = rng:NextInteger(5, 6)
	for index = 1, leaves do
		local around = cursor
			* CFrame.Angles(0, (index / leaves) * 2 * math.pi + rng:NextNumber(-0.2, 0.2), 0)
		local leaf = Parts.block(
			model,
			"Leaves",
			Vector3.new(1.8, 0.3, 6),
			around * CFrame.Angles(-0.35, 0, 0) * CFrame.new(0, 0, -2.8),
			leafColor
		)
		Parts.soft(leaf).CastShadow = true
	end
	for index = 1, 2 do
		local nut = Parts.ball(
			model,
			"Coconut",
			0.9,
			cursor * CFrame.Angles(0, index * 2.6, 0) * CFrame.new(0, -0.6, -0.6),
			rgb(130, 90, 60)
		)
		Parts.soft(nut)
	end
	return finishTree(model, trunk :: BasePart)
end

-- A cactus with two arms and a pink flower.
function Flora.cactus(parent: Instance, base: CFrame, rng: Random): Model
	local model = tree(parent, "cacto")
	local green = rgb(90, 190, 110):Lerp(rgb(60, 170, 140), rng:NextNumber())
	local height = rng:NextNumber(5, 7.5)
	local trunk = Parts.cylinder(
		model,
		"Trunk",
		height + 1,
		2,
		base * CFrame.new(0, (height - 1) / 2, 0),
		green,
		Enum.Material.SmoothPlastic
	)
	Parts.quiet(trunk)
	Parts.soft(Parts.ball(model, "Top", 2, base * CFrame.new(0, height, 0), green))
	for side = -1, 1, 2 do
		local armHeight = height * rng:NextNumber(0.35, 0.55)
		local spin = base * CFrame.Angles(0, rng:NextNumber(0, 0.4), 0)
		Parts.soft(
			Parts.block(
				model,
				"Arm",
				Vector3.new(2.2, 1.1, 1.1),
				spin * CFrame.new(side * 1.6, armHeight, 0),
				green
			)
		)
		local up = rng:NextNumber(1.8, 2.8)
		Parts.soft(
			Parts.cylinder(
				model,
				"Arm",
				up,
				1.15,
				spin * CFrame.new(side * 2.5, armHeight + up / 2 - 0.4, 0),
				green
			)
		)
	end
	Parts.soft(
		Parts.ball(
			model,
			"Flower",
			0.9,
			base * CFrame.new(0.3, height + 0.9, 0),
			rgb(255, 120, 180)
		)
	)
	return finishTree(model, trunk)
end

-- A fruta-estrela tree: green crown with spots where fruit hangs.
-- Returns the tree and the CFrames where fruit can hang.
function Flora.fruitTree(parent: Instance, base: CFrame, rng: Random): (Model, { CFrame })
	local model = tree(parent, "fruta_estrela")
	local trunkHeight = rng:NextNumber(4.5, 5.5)
	local trunk = Parts.cylinder(
		model,
		"Trunk",
		trunkHeight + 1.5,
		1.6,
		base * CFrame.new(0, (trunkHeight - 1.5) / 2, 0),
		Palette.TRUNK,
		Enum.Material.Wood
	)
	Parts.quiet(trunk)
	local crown = 7.5
	local leafColor = rgb(110, 214, 120)
	Parts.soft(
		Parts.ball(model, "Leaves", crown, base * CFrame.new(0, trunkHeight + 2.2, 0), leafColor)
	).CastShadow =
		true
	Parts.soft(
		Parts.ball(
			model,
			"Leaves",
			4.6,
			base * CFrame.new(2.6, trunkHeight + 1, 1),
			leafColor:Lerp(WHITE, 0.12)
		)
	).CastShadow =
		true
	Parts.soft(
		Parts.ball(
			model,
			"Leaves",
			4.6,
			base * CFrame.new(-2.5, trunkHeight + 1.3, -1),
			leafColor:Lerp(WHITE, 0.08)
		)
	).CastShadow =
		true
	local spots = {}
	for index = 1, 3 do
		local angle = index / 3 * 2 * math.pi + rng:NextNumber(-0.3, 0.3)
		table.insert(
			spots,
			base * CFrame.Angles(0, angle, 0) * CFrame.new(0, trunkHeight + 0.2, -3.4)
		)
	end
	return finishTree(model, trunk), spots
end

-- Small things ----------------------------------------------------------------

function Flora.bush(parent: Instance, base: CFrame, rng: Random, colors: { Color3 }?)
	local color = pick(rng, colors or Palette.GREEN_LEAVES)
	local size = rng:NextNumber(2.4, 3.6)
	Parts.soft(Parts.ball(parent, "Bush", size, base * CFrame.new(0, size * 0.3, 0), color))
	Parts.soft(
		Parts.ball(
			parent,
			"Bush",
			size * 0.75,
			base * CFrame.new(size * 0.45, size * 0.2, rng:NextNumber(-0.5, 0.5)),
			color:Lerp(WHITE, 0.12)
		)
	)
	if rng:NextNumber() < 0.5 then
		Parts.soft(
			Parts.ball(
				parent,
				"Berry",
				0.6,
				base * CFrame.new(-size * 0.25, size * 0.62, -size * 0.2),
				pick(rng, Palette.FLOWERS)
			)
		)
	end
end

function Flora.flower(parent: Instance, base: CFrame, rng: Random, color: Color3?)
	local stem = rng:NextNumber(0.9, 1.7)
	Parts.soft(
		Parts.cylinder(
			parent,
			"Stem",
			stem + 1,
			0.25,
			base * CFrame.new(0, (stem - 1) / 2, 0),
			rgb(70, 170, 70)
		)
	)
	local head = color or pick(rng, Palette.FLOWERS)
	if rng:NextNumber() < 0.5 then
		Parts.soft(
			Parts.ball(
				parent,
				"Flower",
				rng:NextNumber(0.8, 1.2),
				base * CFrame.new(0, stem, 0),
				head
			)
		)
	else
		-- A daisy: a flat disc of petals.
		Parts.soft(
			Parts.cylinder(
				parent,
				"Flower",
				0.3,
				rng:NextNumber(1.1, 1.5),
				base * CFrame.new(0, stem, 0) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), 0, 0),
				head
			)
		)
	end
end

-- A few flowers around a spot.
function Flora.flowerPatch(parent: Instance, base: CFrame, rng: Random)
	local color = pick(rng, Palette.FLOWERS)
	for _ = 1, rng:NextInteger(3, 5) do
		local offset = CFrame.new(rng:NextNumber(-2.2, 2.2), 0, rng:NextNumber(-2.2, 2.2))
		Flora.flower(parent, base * offset, rng, if rng:NextNumber() < 0.7 then color else nil)
	end
end

function Flora.mushroom(parent: Instance, base: CFrame, rng: Random, giant: boolean)
	local scale = if giant then rng:NextNumber(3, 4.2) else rng:NextNumber(0.7, 1.3)
	local caps = { rgb(255, 90, 110), rgb(255, 140, 200), rgb(190, 120, 255), rgb(255, 170, 70) }
	local stemHeight = 1.4 * scale
	local stem = Parts.cylinder(
		parent,
		"MushroomStem",
		stemHeight + 0.6,
		0.7 * scale,
		base * CFrame.new(0, (stemHeight - 0.6) / 2, 0),
		rgb(255, 246, 230)
	)
	local cap = Parts.ball(
		parent,
		"MushroomCap",
		2 * scale,
		base * CFrame.new(0, stemHeight + 0.15 * scale, 0),
		pick(rng, caps)
	)
	if giant then
		Parts.quiet(stem)
		Parts.soft(cap).CastShadow = true
		-- White dots on the giant ones.
		for index = 1, 3 do
			local dot = Parts.ball(
				parent,
				"MushroomDot",
				0.5 * scale,
				base
					* CFrame.new(0, stemHeight + 0.15 * scale, 0)
					* CFrame.Angles(0, index * 2.1, 0)
					* CFrame.Angles(0.75, 0, 0)
					* CFrame.new(0, 0.82 * scale, 0),
				WHITE
			)
			Parts.soft(dot)
		end
	else
		Parts.soft(stem)
		Parts.soft(cap)
	end
end

-- A rounded rock; big ones collide.
function Flora.rock(parent: Instance, base: CFrame, rng: Random, size: number, color: Color3?): Part
	local rock = Parts.ball(
		parent,
		"Rock",
		size,
		base * CFrame.new(0, size * 0.18, 0),
		color or pick(rng, Palette.ROCKS),
		Enum.Material.Slate
	)
	if size < 3 then
		Parts.soft(rock)
	else
		Parts.quiet(rock).CastShadow = true
		if rng:NextNumber() < 0.6 then
			local pebble = Parts.ball(
				parent,
				"Rock",
				size * 0.5,
				base * CFrame.new(size * 0.55, size * 0.05, rng:NextNumber(-0.5, 0.5)),
				rock.Color:Lerp(WHITE, 0.1),
				Enum.Material.Slate
			)
			Parts.quiet(pebble)
		end
	end
	return rock
end

function Flora.shell(parent: Instance, base: CFrame, rng: Random)
	local colors =
		{ rgb(255, 200, 210), rgb(255, 236, 214), rgb(255, 170, 150), rgb(230, 210, 255) }
	local shell = Parts.ball(
		parent,
		"Shell",
		rng:NextNumber(0.7, 1.1),
		base * CFrame.new(0, 0.15, 0),
		pick(rng, colors)
	)
	Parts.soft(shell)
end

function Flora.starfish(parent: Instance, base: CFrame, rng: Random)
	local color = pick(rng, { rgb(255, 140, 90), rgb(255, 110, 150), rgb(255, 190, 80) })
	for index = 0, 2 do
		local arm = Parts.block(
			parent,
			"Starfish",
			Vector3.new(0.45, 0.25, 2.2),
			base * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, index * math.pi / 3, 0),
			color
		)
		Parts.soft(arm)
	end
end

function Flora.iceCrystal(parent: Instance, base: CFrame, rng: Random)
	local color = pick(rng, { rgb(180, 235, 255), rgb(205, 225, 255), rgb(170, 255, 245) })
	for index = 1, 3 do
		local height = rng:NextNumber(2.5, 5.5)
		local shard = Parts.block(
			parent,
			"IceCrystal",
			Vector3.new(1.1, height + 1, 1.1),
			base
				* CFrame.Angles(
					rng:NextNumber(-0.45, 0.45),
					index * 2.1,
					rng:NextNumber(-0.45, 0.45)
				)
				* CFrame.new(0, (height - 1) / 2, 0)
				* CFrame.Angles(0, math.pi / 4, 0),
			color,
			Enum.Material.Ice
		)
		shard.Transparency = 0.15
		Parts.soft(shard)
	end
end

function Flora.snowman(parent: Instance, base: CFrame)
	local snow = rgb(250, 252, 255)
	local model = Parts.model(parent, "BonecoDeNeve")
	Parts.quiet(
		Parts.ball(model, "Body", 4.2, base * CFrame.new(0, 1.6, 0), snow, Enum.Material.Snow)
	)
	Parts.quiet(
		Parts.ball(model, "Body", 3.2, base * CFrame.new(0, 4.6, 0), snow, Enum.Material.Snow)
	)
	local head = base * CFrame.new(0, 6.9, 0)
	Parts.quiet(Parts.ball(model, "Head", 2.4, head, snow, Enum.Material.Snow))
	Parts.soft(
		Parts.cylinder(
			model,
			"Nose",
			1.1,
			0.35,
			head * CFrame.new(0, 0, -1.4) * CFrame.Angles(-math.pi / 2, 0, 0),
			rgb(255, 140, 40)
		)
	)
	for side = -1, 1, 2 do
		Parts.soft(
			Parts.ball(
				model,
				"Eye",
				0.35,
				head * CFrame.new(side * 0.45, 0.35, -1.05),
				rgb(40, 40, 50)
			)
		)
	end
	Parts.soft(
		Parts.cylinder(model, "Hat", 1.6, 1.6, head * CFrame.new(0, 1.6, 0), rgb(60, 60, 90))
	)
	Parts.soft(
		Parts.cylinder(model, "HatBrim", 0.2, 2.5, head * CFrame.new(0, 0.9, 0), rgb(60, 60, 90))
	)
	Parts.soft(
		Parts.cylinder(
			model,
			"Scarf",
			0.6,
			2.8,
			base * CFrame.new(0, 5.9, 0),
			rgb(255, 90, 120),
			Enum.Material.Fabric
		)
	)
end

function Flora.igloo(parent: Instance, base: CFrame)
	local model = Parts.model(parent, "Iglu")
	local ice = rgb(236, 248, 255)
	Parts.quiet(
		Parts.ball(model, "Dome", 11, base * CFrame.new(0, -0.5, 0), ice, Enum.Material.Ice)
	)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Tunnel",
			3.4,
			4.2,
			base * CFrame.new(0, 1.2, -5.4) * CFrame.Angles(math.pi / 2, 0, 0),
			ice,
			Enum.Material.Ice
		)
	)
	Parts.soft(
		Parts.block(
			model,
			"Door",
			Vector3.new(2.4, 2.4, 0.2),
			base * CFrame.new(0, 1.4, -7.1),
			rgb(70, 90, 140)
		)
	)
end

function Flora.coral(parent: Instance, base: CFrame, rng: Random)
	local colors = { rgb(255, 120, 160), rgb(255, 170, 90), rgb(190, 120, 255), rgb(120, 220, 255) }
	local color = pick(rng, colors)
	for index = 1, rng:NextInteger(2, 3) do
		local height = rng:NextNumber(1.5, 3.2)
		Parts.soft(
			Parts.cylinder(
				parent,
				"Coral",
				height + 0.6,
				rng:NextNumber(0.5, 0.9),
				base
					* CFrame.Angles(rng:NextNumber(-0.5, 0.5), index * 2, rng:NextNumber(-0.5, 0.5))
					* CFrame.new(0, (height - 0.6) / 2, 0),
				color
			)
		)
	end
	Parts.soft(
		Parts.ball(
			parent,
			"Coral",
			rng:NextNumber(1.2, 1.8),
			base * CFrame.new(0, 0.4, 0),
			color:Lerp(WHITE, 0.2)
		)
	)
end

function Flora.kelp(parent: Instance, base: CFrame, rng: Random)
	local color = rgb(80, 190, 120):Lerp(rgb(150, 220, 90), rng:NextNumber())
	local cursor = base * CFrame.new(0, -0.5, 0)
	for _ = 1, 3 do
		local length = rng:NextNumber(2.2, 3.2)
		cursor = cursor * CFrame.Angles(rng:NextNumber(-0.25, 0.25), 0, rng:NextNumber(-0.25, 0.25))
		Parts.soft(
			Parts.cylinder(
				parent,
				"Kelp",
				length,
				0.45,
				cursor * CFrame.new(0, length / 2, 0),
				color
			)
		)
		cursor = cursor * CFrame.new(0, length * 0.9, 0)
	end
end

-- A clump of tall grass blades (used for fibra pickups).
function Flora.grassClump(parent: Instance, base: CFrame, rng: Random): { BasePart }
	local blades = {}
	local color = rgb(120, 205, 90):Lerp(rgb(170, 220, 90), rng:NextNumber())
	for index = 1, 3 do
		local height = rng:NextNumber(2.2, 3.2)
		local blade = Parts.wedge(
			parent,
			"Blade",
			Vector3.new(0.25, height, 0.9),
			base
				* CFrame.Angles(0, index * 2.1, 0)
				* CFrame.new(0.3, height / 2 - 0.3, 0)
				* CFrame.Angles(0.12, 0, 0),
			color
		)
		Parts.soft(blade)
		table.insert(blades, blade)
	end
	return blades
end

return Flora
