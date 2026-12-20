--!strict
-- The village buildings you can walk into: the school (escola), the library
-- (biblioteca), the university (universidade) and the blacksmith's workshop
-- (oficina). Each one holds its books (tag Book) and the spot where its NPC
-- stands (tag NpcSpawn).
--
-- Every builder gets `base`: a CFrame on the ground at the middle of the
-- footprint, UpVector = up, LookVector = out through the front door. Local
-- coordinates: x to the right, y up, the front wall at z = -depth / 2.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Tags = require(Shared:WaitForChild("Tags"))

local Palette = require(script.Parent:WaitForChild("Palette"))
local Parts = require(script.Parent:WaitForChild("Parts"))

local Buildings = {}

local rgb = Palette.rgb
local WALL = 1 -- wall thickness
local FASCIA = 3.5 -- wall above the ceiling, hiding the roof's underside
local FLOOR_TOP = 0.5 -- floor height above the ground at the centre

local FIELD_COLORS: { [string]: Color3 } = {
	Geologia = rgb(214, 140, 90),
	Biologia = rgb(90, 200, 110),
	["Engenharia"] = rgb(255, 150, 60),
	["Física"] = rgb(90, 150, 255),
	["Química"] = rgb(190, 110, 255),
	Astronomia = rgb(80, 90, 210),
	["Exótica"] = rgb(255, 110, 200),
}

export type HallSpec = {
	name: string,
	label: string, -- painted over the door
	width: number,
	depth: number,
	height: number, -- clear height inside
	wall: Color3,
	trim: Color3,
	roof: Color3,
	floor: Color3,
	doorWidth: number,
	doorHeight: number,
	openFront: boolean?,
}

local function window(model: Model, cframe: CFrame)
	-- The pane goes through the wall, so it glows inside and outside.
	local pane = Parts.block(
		model,
		"Window",
		Vector3.new(2.6, 3, WALL + 0.3),
		cframe,
		rgb(170, 215, 255),
		Enum.Material.Glass
	)
	pane.Transparency = 0.35
	Parts.quiet(pane)
	Parts.quiet(
		Parts.block(model, "WindowFrame", Vector3.new(3.3, 3.7, WALL + 0.12), cframe, Palette.WHITE)
	)
	-- A little roof over the window.
	Parts.soft(
		Parts.block(
			model,
			"WindowTrim",
			Vector3.new(3.7, 0.35, WALL + 0.9),
			cframe * CFrame.new(0, 2.05, 0),
			Palette.WHITE
		)
	)
end

local function flowerBox(model: Model, cframe: CFrame, rng: Random)
	Parts.soft(
		Parts.block(
			model,
			"FlowerBox",
			Vector3.new(3.2, 0.8, 0.9),
			cframe,
			Palette.WOOD,
			Enum.Material.WoodPlanks
		)
	)
	for index = -1, 1 do
		Parts.soft(
			Parts.ball(
				model,
				"Flower",
				0.75,
				cframe * CFrame.new(index * 1, 0.6, 0),
				Palette.FLOWERS[rng:NextInteger(1, #Palette.FLOWERS)]
			)
		)
	end
end

-- A pointy gable roof: two sloped halves with rows of tiles, a rounded
-- ridge and an overhang. The ridge runs along the local X axis; `top` is
-- the height of the wall tops above `base`.
local function gableRoof(
	model: Model,
	base: CFrame,
	width: number,
	depth: number,
	top: number,
	color: Color3
)
	local reach = depth / 2 + 1.4
	local rise = math.max(depth * 0.5, 4)
	local span = width + 2
	local angle = math.atan2(rise, reach)
	local slant = math.sqrt(rise * rise + reach * reach)
	local tile = color:Lerp(rgb(90, 50, 60), 0.22)
	model:SetAttribute("RoofRise", rise)
	for side = -1, 1, 2 do
		-- A wedge is high at its back (+Z): both halves rise to the ridge.
		local slope = Parts.wedge(
			model,
			"Roof",
			Vector3.new(span, rise, reach),
			base
				* CFrame.new(0, top + rise / 2, side * reach / 2)
				* CFrame.Angles(0, if side > 0 then math.pi else 0, 0),
			color
		)
		Parts.quiet(slope).CastShadow = true
		-- Rows of tiles along the slope.
		for row = 1, 4 do
			local t = (row - 0.45) / 4.2
			local along = base
				* CFrame.new(0, top + rise * t, side * reach * (1 - t))
				* CFrame.Angles(side * angle, 0, 0)
				* CFrame.new(0, 0.18, 0)
			Parts.quiet(
				Parts.block(model, "Tiles", Vector3.new(span + 0.2, 0.35, slant / 5.2), along, tile)
			)
		end
	end
	Parts.quiet(
		Parts.cylinder(
			model,
			"Ridge",
			span + 0.6,
			1.1,
			base * CFrame.new(0, top + rise, 0) * CFrame.Angles(0, 0, -math.pi / 2),
			tile:Lerp(Palette.WHITE, 0.25)
		)
	)
end

-- The shell of a building: plinth, floor, walls with a doorway, ceiling, a
-- round roof, white trims, glowing windows, a sign and a ceiling lamp.
-- Returns the model and the CFrame of the middle of the floor.
function Buildings.hall(
	parent: Instance,
	base: CFrame,
	spec: HallSpec,
	rng: Random
): (Model, CFrame)
	local model = Parts.model(nil, spec.name)
	local W, D, H = spec.width, spec.depth, spec.height
	local wallHeight = H + 1 + FASCIA
	local wallY = FLOOR_TOP + wallHeight / 2
	local top = FLOOR_TOP + wallHeight

	Parts.quiet(
		Parts.block(
			model,
			"Plinth",
			Vector3.new(W + 1.4, 3, D + 1.4),
			base * CFrame.new(0, FLOOR_TOP - 1.55, 0),
			Palette.STONE,
			Enum.Material.Cobblestone
		)
	)
	Parts.quiet(
		Parts.block(
			model,
			"Floor",
			Vector3.new(W - 0.4, 0.3, D - 0.4),
			base * CFrame.new(0, FLOOR_TOP - 0.15, 0),
			spec.floor,
			Enum.Material.WoodPlanks
		)
	)

	Parts.quiet(
		Parts.block(
			model,
			"Wall",
			Vector3.new(W, wallHeight, WALL),
			base * CFrame.new(0, wallY, D / 2 - WALL / 2),
			spec.wall
		)
	)
	for side = -1, 1, 2 do
		Parts.quiet(
			Parts.block(
				model,
				"Wall",
				Vector3.new(WALL, wallHeight, D - 2 * WALL),
				base * CFrame.new(side * (W / 2 - WALL / 2), wallY, 0),
				spec.wall
			)
		)
	end

	local frontZ = -D / 2 + WALL / 2
	if spec.openFront then
		-- A beam across the top of the open front.
		Parts.quiet(
			Parts.block(
				model,
				"Wall",
				Vector3.new(W, FASCIA + 1.2, WALL),
				base * CFrame.new(0, top - (FASCIA + 1.2) / 2, frontZ),
				spec.wall
			)
		)
	else
		local segment = (W - spec.doorWidth) / 2
		for side = -1, 1, 2 do
			Parts.quiet(
				Parts.block(
					model,
					"Wall",
					Vector3.new(segment, wallHeight, WALL),
					base * CFrame.new(side * (spec.doorWidth / 2 + segment / 2), wallY, frontZ),
					spec.wall
				)
			)
		end
		local lintel = wallHeight - spec.doorHeight
		Parts.quiet(
			Parts.block(
				model,
				"Wall",
				Vector3.new(spec.doorWidth, lintel, WALL),
				base * CFrame.new(0, FLOOR_TOP + spec.doorHeight + lintel / 2, frontZ),
				spec.wall
			)
		)
		-- White door frame.
		for side = -1, 1, 2 do
			Parts.quiet(
				Parts.block(
					model,
					"DoorFrame",
					Vector3.new(0.6, spec.doorHeight, WALL + 0.3),
					base
						* CFrame.new(
							side * (spec.doorWidth / 2 + 0.3),
							FLOOR_TOP + spec.doorHeight / 2,
							frontZ
						),
					spec.trim
				)
			)
		end
		Parts.quiet(
			Parts.block(
				model,
				"DoorFrame",
				Vector3.new(spec.doorWidth + 1.2, 0.6, WALL + 0.3),
				base * CFrame.new(0, FLOOR_TOP + spec.doorHeight + 0.3, frontZ),
				spec.trim
			)
		)
		-- Windows and flower boxes beside the door.
		if segment >= 5 then
			for side = -1, 1, 2 do
				local x = side * (spec.doorWidth / 2 + segment / 2)
				window(model, base * CFrame.new(x, FLOOR_TOP + 5, frontZ))
				flowerBox(model, base * CFrame.new(x, FLOOR_TOP + 2.9, frontZ - 0.9), rng)
			end
		end
	end

	-- Side and back windows.
	for side = -1, 1, 2 do
		for _, z in { -D / 4, D / 4 } do
			window(
				model,
				base
					* CFrame.new(side * (W / 2 - WALL / 2), FLOOR_TOP + 5, z)
					* CFrame.Angles(0, math.pi / 2, 0)
			)
		end
		window(model, base * CFrame.new(side * (W / 2 - 3.5), FLOOR_TOP + 5, D / 2 - WALL / 2))
	end

	Parts.quiet(
		Parts.block(
			model,
			"Ceiling",
			Vector3.new(W - 2 * WALL, 1, D - 2 * WALL),
			base * CFrame.new(0, FLOOR_TOP + H + 0.5, 0),
			Palette.CREAM
		)
	)
	gableRoof(model, base, W, D, top, spec.roof)

	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			Parts.quiet(
				Parts.block(
					model,
					"Trim",
					Vector3.new(1.5, wallHeight, 1.5),
					base * CFrame.new(sx * (W / 2 - 0.5), wallY, sz * (D / 2 - 0.5)),
					spec.trim
				)
			)
		end
	end

	local sign = Parts.block(
		model,
		"Sign",
		Vector3.new(math.max(#spec.label * 1.1 + 2, 7), 2, 0.3),
		base * CFrame.new(0, FLOOR_TOP + spec.doorHeight + 2.2, -D / 2 - 0.2),
		Palette.WHITE
	)
	Parts.quiet(sign)
	Parts.sign(sign, Enum.NormalId.Front, spec.label, rgb(90, 70, 140))

	local lamp = Parts.ball(
		model,
		"Lamp",
		1.4,
		base * CFrame.new(0, FLOOR_TOP + H - 0.7, 0),
		Palette.WARM_LIGHT,
		Enum.Material.Neon
	)
	Parts.soft(lamp)
	Parts.light(lamp, Palette.WARM_LIGHT, 18, 0.55)

	model.PrimaryPart = model:FindFirstChild("Floor") :: BasePart
	model.Parent = parent
	return model, base * CFrame.new(0, FLOOR_TOP, 0)
end

-- Books ----------------------------------------------------------------------

-- A lectern facing a reader in front of it (along the CFrame's LookVector).
-- Returns the CFrame of the slanted top, where a book lies.
local function lectern(parent: Instance, floor: CFrame): CFrame
	Parts.quiet(
		Parts.cylinder(
			parent,
			"LecternBase",
			0.3,
			1.8,
			floor * CFrame.new(0, 0.15, 0),
			Palette.WOOD,
			Enum.Material.Wood
		)
	)
	Parts.quiet(
		Parts.cylinder(
			parent,
			"LecternPost",
			3,
			0.6,
			floor * CFrame.new(0, 1.6, 0),
			Palette.WOOD,
			Enum.Material.Wood
		)
	)
	local top = floor * CFrame.new(0, 3.2, 0) * CFrame.Angles(-0.35, 0, 0)
	Parts.quiet(
		Parts.block(
			parent,
			"LecternTop",
			Vector3.new(2.8, 0.25, 2.1),
			top,
			Palette.LIGHT_WOOD,
			Enum.Material.Wood
		)
	)
	return top * CFrame.new(0, 0.2, 0)
end

-- An open book on a lectern, ready to be read: a Book model with
-- ScienceId and Place (Gameplay adds the prompt).
function Buildings.book(
	parent: Instance,
	floor: CFrame,
	science: GameData.Science,
	place: string
): Model
	local stand = Parts.model(parent, "Atril")
	local at = lectern(stand, floor)
	local model = Instance.new("Model")
	model.Name = "Livro_" .. science.id
	local color = FIELD_COLORS[science.field] or rgb(255, 120, 170)
	local cover = Parts.block(model, "Cover", Vector3.new(2.5, 0.16, 1.8), at, color)
	Parts.soft(cover)
	for side = -1, 1, 2 do
		local page = Parts.block(
			model,
			"Pages",
			Vector3.new(1.15, 0.14, 1.65),
			at * CFrame.new(side * 0.6, 0.12, 0) * CFrame.Angles(0, 0, side * 0.08),
			Palette.CREAM
		)
		Parts.soft(page)
	end
	Parts.soft(
		Parts.block(
			model,
			"Ribbon",
			Vector3.new(0.22, 0.04, 1.2),
			at * CFrame.new(0.05, 0.2, 0.45),
			rgb(255, 90, 120)
		)
	)

	-- A few sparkles so kids notice books from across the room.
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "Sparkles"
	sparkles.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5))
	sparkles.LightEmission = 1
	sparkles.Rate = 3
	sparkles.Lifetime = NumberRange.new(0.8, 1.4)
	sparkles.Speed = NumberRange.new(0.6, 1.2)
	sparkles.SpreadAngle = Vector2.new(40, 40)
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Parent = cover

	model.PrimaryPart = cover
	model:SetAttribute("ScienceId", science.id)
	model:SetAttribute("Place", place)
	CollectionService:AddTag(model, Tags.Book)
	model.Parent = parent
	return model
end

-- Where an NPC stands: an invisible marker on the floor, looking where the
-- NPC should face.
function Buildings.npcSpawn(parent: Instance, npcId: string, cframe: CFrame): Part
	local marker = Parts.marker(parent, "NpcSpawn_" .. npcId, cframe * CFrame.new(0, 0.1, 0))
	marker:SetAttribute("NpcId", npcId)
	CollectionService:AddTag(marker, Tags.NpcSpawn)
	return marker
end

-- Puts the books of a place on lecterns at the given floor CFrames.
local function placeBooks(
	parent: Instance,
	place: string,
	spots: { CFrame },
	filter: ((GameData.Science) -> boolean)?
)
	local books = {}
	for _, science in GameData.booksAt(place) do
		if not filter or filter(science) then
			table.insert(books, science)
		end
	end
	for index, science in books do
		local spot = spots[index]
		if not spot then
			warn(`[Earth] no room for the book {science.id} at {place}`)
			break
		end
		Buildings.book(parent, spot, science, place)
	end
end

-- A room at the back of a hall behind a locked door. Returns the CFrame of
-- the middle of the room's floor. The door is a LockedDoor: each player
-- passes once a villager unlocks it for them (see LockedDoorController).
local function lockedRoom(
	model: Model,
	floor: CFrame,
	width: number,
	depth: number,
	height: number,
	roomDepth: number,
	roomId: string,
	label: string,
	hint: string
): CFrame
	local backZ = depth / 2 - WALL
	local wallZ = backZ - roomDepth
	local inner = width - 2 * WALL
	local doorWidth = 5
	local doorHeight = 8
	local segment = (inner - doorWidth) / 2
	for side = -1, 1, 2 do
		Parts.quiet(
			Parts.block(
				model,
				"Partition",
				Vector3.new(segment, height, WALL),
				floor * CFrame.new(side * (doorWidth / 2 + segment / 2), height / 2, wallZ),
				Palette.CREAM
			)
		)
	end
	local lintel = Parts.block(
		model,
		"Lintel",
		Vector3.new(doorWidth, height - doorHeight, WALL),
		floor * CFrame.new(0, doorHeight + (height - doorHeight) / 2, wallZ),
		Palette.CREAM
	)
	Parts.quiet(lintel)
	Parts.sign(lintel, Enum.NormalId.Front, label, rgb(90, 70, 140))
	local door = Parts.block(
		model,
		"LockedDoor",
		Vector3.new(doorWidth, doorHeight, 0.6),
		floor * CFrame.new(0, doorHeight / 2, wallZ),
		rgb(150, 100, 70),
		Enum.Material.Wood
	)
	door:SetAttribute("Room", roomId)
	door:SetAttribute("Hint", hint)
	CollectionService:AddTag(door, Tags.LockedDoor)
	Parts.soft(
		Parts.ball(
			model,
			"Lock",
			0.8,
			floor * CFrame.new(1.6, doorHeight / 2, wallZ - 0.4),
			rgb(255, 210, 80),
			Enum.Material.Metal
		)
	)
	return floor * CFrame.new(0, 0, (wallZ + backZ) / 2)
end

-- Furniture ------------------------------------------------------------------

local function desk(parent: Instance, floor: CFrame, size: Vector3, color: Color3)
	Parts.quiet(
		Parts.block(
			parent,
			"DeskTop",
			Vector3.new(size.X, 0.4, size.Z),
			floor * CFrame.new(0, size.Y - 0.2, 0),
			color,
			Enum.Material.Wood
		)
	)
	Parts.quiet(
		Parts.block(
			parent,
			"DeskLeg",
			Vector3.new(size.X * 0.8, size.Y - 0.4, size.Z * 0.5),
			floor * CFrame.new(0, (size.Y - 0.4) / 2, 0),
			color:Lerp(Color3.new(0, 0, 0), 0.15),
			Enum.Material.Wood
		)
	)
end

local function blackboard(parent: Instance, cframe: CFrame, width: number, text: string)
	Parts.quiet(
		Parts.block(
			parent,
			"BoardFrame",
			Vector3.new(width + 0.8, 5.6, 0.25),
			cframe * CFrame.new(0, 0, 0.1),
			Palette.WOOD,
			Enum.Material.Wood
		)
	)
	local board =
		Parts.block(parent, "Blackboard", Vector3.new(width, 4.8, 0.3), cframe, rgb(46, 96, 80))
	Parts.quiet(board)
	Parts.sign(board, Enum.NormalId.Front, text, rgb(240, 250, 240), Enum.Font.Cartoon)
end

local function bookshelf(parent: Instance, floor: CFrame, rng: Random)
	local wood = Palette.WOOD
	Parts.quiet(
		Parts.block(
			parent,
			"Shelf",
			Vector3.new(6, 8, 0.5),
			floor * CFrame.new(0, 4, 0.6),
			wood,
			Enum.Material.WoodPlanks
		)
	)
	for level = 0, 2 do
		local y = 0.6 + level * 2.6
		Parts.quiet(
			Parts.block(
				parent,
				"ShelfBoard",
				Vector3.new(6, 0.3, 1.6),
				floor * CFrame.new(0, y, 0),
				wood,
				Enum.Material.WoodPlanks
			)
		)
		-- A row of books.
		local color = Palette.ROOFS[rng:NextInteger(1, #Palette.ROOFS)]
		Parts.soft(
			Parts.block(
				parent,
				"Books",
				Vector3.new(rng:NextNumber(3.5, 5.4), 1.9, 1.1),
				floor * CFrame.new(rng:NextNumber(-0.4, 0.4), y + 1.1, 0.05),
				color,
				Enum.Material.Fabric
			)
		)
	end
end

-- The buildings ----------------------------------------------------------------

-- The school: four books on lecterns, a blackboard, little desks, and the
-- teacher near the door.
function Buildings.escola(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	rng: Random
): Model
	local model, floor = Buildings.hall(parent, base, {
		name = "Escola",
		label = "ESCOLA",
		width = width,
		depth = depth,
		height = 11,
		wall = rgb(255, 236, 190),
		trim = Palette.WHITE,
		roof = rgb(255, 120, 120),
		floor = rgb(226, 176, 128),
		doorWidth = 7,
		doorHeight = 9,
	}, rng)
	local backZ = depth / 2 - WALL
	blackboard(model, floor * CFrame.new(0, 5, backZ - 0.3), 10, "A B C  1 2 3\n☀️ 🌍 🌙")
	desk(
		model,
		floor * CFrame.new(-7, 0, backZ - 3.5),
		Vector3.new(5, 2.6, 2.4),
		rgb(214, 150, 100)
	)
	Parts.soft(
		Parts.ball(model, "Globe", 1.6, floor * CFrame.new(-8, 3.5, backZ - 3.5), rgb(90, 170, 255))
	)
	-- Little desks in two rows.
	for row = 0, 1 do
		for column = -1, 1 do
			desk(
				model,
				floor * CFrame.new(column * 5.5, 0, 1 - row * 4.5),
				Vector3.new(3, 2.2, 2),
				Palette.WALLS[(row * 3 + column + 2) % #Palette.WALLS + 1]:Lerp(
					rgb(200, 150, 110),
					0.4
				)
			)
		end
	end
	Parts.soft(
		Parts.block(
			model,
			"Rug",
			Vector3.new(12, 0.1, 9),
			floor * CFrame.new(0, 0.06, -1),
			rgb(255, 180, 200),
			Enum.Material.Fabric
		)
	)
	-- Four lecterns along the side walls, facing the middle of the room.
	local sideX = width / 2 - WALL - 2.4
	placeBooks(model, "escola", {
		floor * CFrame.new(-sideX, 0, -2.5) * CFrame.Angles(0, -math.pi / 2, 0),
		floor * CFrame.new(-sideX, 0, 3.5) * CFrame.Angles(0, -math.pi / 2, 0),
		floor * CFrame.new(sideX, 0, -2.5) * CFrame.Angles(0, math.pi / 2, 0),
		floor * CFrame.new(sideX, 0, 3.5) * CFrame.Angles(0, math.pi / 2, 0),
		floor * CFrame.new(5, 0, backZ - 3),
	})
	-- The teacher waits just inside the door, facing it.
	Buildings.npcSpawn(model, "professora", floor * CFrame.new(-4.5, 0, -depth / 2 + 4.5))
	return model
end

-- The library: shelves full of books, the astronomy book on a lectern, a
-- hanging solar system, and the librarian behind his desk.
function Buildings.biblioteca(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	rng: Random
): Model
	local model, floor = Buildings.hall(parent, base, {
		name = "Biblioteca",
		label = "BIBLIOTECA",
		width = width,
		depth = depth,
		height = 14,
		wall = rgb(214, 236, 255),
		trim = Palette.WHITE,
		roof = rgb(100, 140, 255),
		floor = rgb(200, 150, 110),
		doorWidth = 7,
		doorHeight = 9,
	}, rng)
	local backZ = depth / 2 - WALL
	local sideX = width / 2 - WALL
	-- Shelves face the room (their LookVector) with their backs to the walls.
	for _, z in { -3.5, 3.5 } do
		bookshelf(
			model,
			floor * CFrame.new(-sideX + 0.9, 0, z) * CFrame.Angles(0, -math.pi / 2, 0),
			rng
		)
		bookshelf(
			model,
			floor * CFrame.new(sideX - 0.9, 0, z) * CFrame.Angles(0, math.pi / 2, 0),
			rng
		)
	end
	for _, x in { -6.5, 6.5 } do
		bookshelf(model, floor * CFrame.new(x, 0, backZ - 0.9), rng)
	end
	-- Two round towers at the front corners, with pointy blue caps.
	local towerHeight = 14 + 1 + FASCIA + 6
	for side = -1, 1, 2 do
		local tower = floor * CFrame.new(side * (width / 2), 0, -depth / 2 + 1)
		Parts.quiet(
			Parts.cylinder(
				model,
				"Tower",
				towerHeight,
				7,
				tower * CFrame.new(0, towerHeight / 2 - 1, 0),
				rgb(214, 236, 255)
			)
		).CastShadow =
			true
		Parts.quiet(
			Parts.cylinder(
				model,
				"TowerRim",
				1,
				8,
				tower * CFrame.new(0, towerHeight - 1, 0),
				Palette.WHITE
			)
		)
		for step = 0, 3 do
			Parts.quiet(
				Parts.cylinder(
					model,
					"TowerCap",
					1.6,
					7.6 - step * 1.9,
					tower * CFrame.new(0, towerHeight + step * 1.5, 0),
					rgb(100, 140, 255)
				)
			)
		end
		Parts.soft(
			Parts.ball(
				model,
				"TowerTip",
				1.2,
				tower * CFrame.new(0, towerHeight + 6.2, 0),
				rgb(255, 210, 80)
			)
		)
	end

	-- The archive at the back: old maps and the astronomy book, locked
	-- until the librarian trusts you (after the robot is defeated).
	local archiveDepth = 8
	local archive = lockedRoom(
		model,
		floor,
		width,
		depth,
		14,
		archiveDepth,
		"arquivo",
		"ARQUIVO 🔒",
		"O Arquivo está trancado. Quem tem a chave é o bibliotecário."
	)
	local hallBack = backZ - archiveDepth
	desk(
		model,
		floor * CFrame.new(0, 0, hallBack - 2.6),
		Vector3.new(6, 2.6, 2.4),
		rgb(170, 110, 80)
	)
	-- Reading table.
	desk(model, floor * CFrame.new(3.5, 0, -2), Vector3.new(4, 2.4, 3), rgb(214, 160, 110))
	-- A little solar system hanging from the ceiling.
	local ceiling = floor * CFrame.new(-1, 11, 0)
	local planets = {
		{ 0, 2.2, rgb(255, 210, 80), Enum.Material.Neon },
		{ 2.4, 0.7, rgb(255, 170, 120), Enum.Material.SmoothPlastic },
		{ 3.6, 1.0, rgb(80, 170, 255), Enum.Material.SmoothPlastic },
		{ 5.0, 0.8, rgb(255, 110, 80), Enum.Material.SmoothPlastic },
	}
	for index, planet in planets do
		local angle = index * 1.9
		local hang = 3 + index * 0.4
		local spot = ceiling
			* CFrame.new(math.cos(angle) * planet[1], -hang, math.sin(angle) * planet[1])
		Parts.soft(
			Parts.cylinder(
				model,
				"String",
				hang,
				0.08,
				ceiling
					* CFrame.new(
						math.cos(angle) * planet[1],
						-hang / 2,
						math.sin(angle) * planet[1]
					),
				Palette.WHITE
			)
		)
		Parts.soft(Parts.ball(model, "Planet", planet[2], spot, planet[3], planet[4]))
	end
	-- Lecterns face the door: readers stand between them and the door.
	placeBooks(model, "biblioteca", {
		archive,
		archive * CFrame.new(-3.5, 0, 0),
		archive * CFrame.new(3.5, 0, 0),
	})
	Buildings.npcSpawn(model, "bibliotecario", floor * CFrame.new(0, 0, hallBack - 1.2))
	return model
end

-- The university: white columns, a dome with a telescope, nine books, an
-- orrery and the scientist.
function Buildings.universidade(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	rng: Random
): Model
	local height = 16
	local model, floor = Buildings.hall(parent, base, {
		name = "Universidade",
		label = "UNIVERSIDADE",
		width = width,
		depth = depth,
		height = height,
		wall = rgb(236, 226, 255),
		trim = Palette.WHITE,
		roof = rgb(150, 110, 230),
		floor = rgb(230, 200, 170),
		doorWidth = 7,
		doorHeight = 10,
	}, rng)
	local frontZ = -depth / 2
	local backZ = depth / 2 - WALL
	local wallTop = FLOOR_TOP + height + 1 + FASCIA

	-- The name goes up high, in front of the columns, so they do not hide
	-- letters (it used to sit behind them, over the door).
	local sign = model:FindFirstChild("Sign")
	if sign and sign:IsA("BasePart") then
		sign.Size = Vector3.new(18, 2.8, 0.3)
		sign.CFrame = floor * CFrame.new(0, wallTop - 2.7, frontZ - 3)
	end

	-- Columns and steps in front.
	for _, x in { -11, -4.6, 4.6, 11 } do
		Parts.quiet(
			Parts.cylinder(
				model,
				"Column",
				wallTop - 1,
				1.7,
				floor * CFrame.new(x, (wallTop - 1) / 2, frontZ - 1.6),
				Palette.WHITE
			)
		)
	end
	Parts.quiet(
		Parts.block(
			model,
			"Pediment",
			Vector3.new(26, 1.4, 3.2),
			floor * CFrame.new(0, wallTop - 0.4, frontZ - 1.5),
			Palette.WHITE
		)
	)
	Parts.quiet(
		Parts.block(
			model,
			"Step",
			Vector3.new(26, 0.6, 3.4),
			floor * CFrame.new(0, -0.2, frontZ - 1.6),
			Palette.STONE,
			Enum.Material.Marble
		)
	)

	-- The observatory dome on the roof, with its telescope.
	-- It sits on the ridge of the gable roof.
	local rise = model:GetAttribute("RoofRise")
	local ridge = if typeof(rise) == "number" then rise else 0
	local roofTop = floor * CFrame.new(0, wallTop + ridge - 1, 0)
	Parts.quiet(
		Parts.cylinder(model, "Drum", 5, 11, roofTop * CFrame.new(0, 1.5, 0), Palette.WHITE)
	)
	local dome = Parts.ball(
		model,
		"Dome",
		11,
		roofTop * CFrame.new(0, 4, 0),
		rgb(200, 225, 255),
		Enum.Material.SmoothPlastic
	)
	Parts.quiet(dome).CastShadow = true
	Parts.quiet(
		Parts.cylinder(
			model,
			"Telescope",
			7,
			1.6,
			roofTop * CFrame.new(1.5, 7.5, -1.5) * CFrame.Angles(-0.6, 0, -0.35),
			rgb(255, 200, 90),
			Enum.Material.Metal
		)
	)

	-- Inside: blackboard, orrery, nine lecterns.
	blackboard(
		model,
		floor * CFrame.new(0, 6, backZ - 0.3),
		14,
		"E = mc²   F = m·a\n🚀 ✨ 🪐"
	)
	local orrery = floor * CFrame.new(0, 0, 2)
	Parts.quiet(
		Parts.cylinder(
			model,
			"OrreryBase",
			2.4,
			2.4,
			orrery * CFrame.new(0, 1.2, 0),
			Palette.WOOD,
			Enum.Material.Wood
		)
	)
	Parts.soft(
		Parts.ball(
			model,
			"OrrerySun",
			2.2,
			orrery * CFrame.new(0, 3.8, 0),
			rgb(255, 210, 80),
			Enum.Material.Neon
		)
	)
	local orbitColors =
		{ rgb(255, 170, 120), rgb(80, 170, 255), rgb(255, 110, 80), rgb(255, 210, 150) }
	for index, color in orbitColors do
		local angle = index * 1.7
		local reach = 1.6 + index * 0.9
		Parts.soft(
			Parts.block(
				model,
				"OrreryArm",
				Vector3.new(reach, 0.12, 0.12),
				orrery
					* CFrame.new(0, 3.3, 0)
					* CFrame.Angles(0, angle, 0)
					* CFrame.new(reach / 2, 0, 0),
				rgb(230, 200, 120),
				Enum.Material.Metal
			)
		)
		Parts.soft(
			Parts.ball(
				model,
				"OrreryPlanet",
				0.5 + index * 0.12,
				orrery
					* CFrame.new(0, 3.3, 0)
					* CFrame.Angles(0, angle, 0)
					* CFrame.new(reach, 0, 0),
				color
			)
		)
	end

	local sideX = width / 2 - WALL - 2.4
	-- The advanced wing at the back: the harder books, locked until the
	-- scientist hears what was inside the robot.
	local wingDepth = 10
	local wing = lockedRoom(
		model,
		floor,
		width,
		depth,
		height,
		wingDepth,
		"ala_avancada",
		"ALA AVANÇADA 🔒",
		"A Ala Avançada está trancada. Fale com a cientista depois de derrotar o robô."
	)
	local spots: { CFrame } = {}
	for _, z in { -9, -4.5 } do
		table.insert(spots, floor * CFrame.new(-sideX, 0, z) * CFrame.Angles(0, -math.pi / 2, 0))
		table.insert(spots, floor * CFrame.new(sideX, 0, z) * CFrame.Angles(0, math.pi / 2, 0))
	end
	placeBooks(model, "universidade", spots, function(science: GameData.Science): boolean
		return science.tier <= 1
	end)
	local wingSpots: { CFrame } = {}
	for _, x in { -14, -9, -4.5, 4.5, 9, 14 } do
		table.insert(wingSpots, wing * CFrame.new(x, 0, 2))
	end
	table.insert(wingSpots, wing * CFrame.new(0, 0, 2.5))
	placeBooks(model, "universidade", wingSpots, function(science: GameData.Science): boolean
		return science.tier > 1
	end)

	Buildings.npcSpawn(model, "cientista", floor * CFrame.new(5, 0, -5))
	return model
end

-- The workshop: open in front, with a forge, an anvil, a workbench, tools
-- and a smoking chimney. The blacksmith stands by the anvil.
function Buildings.oficina(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	rng: Random
): Model
	local height = 10
	local model, floor = Buildings.hall(parent, base, {
		name = "Oficina",
		label = "OFICINA",
		width = width,
		depth = depth,
		height = height,
		wall = rgb(255, 214, 190),
		trim = Palette.WHITE,
		roof = rgb(255, 150, 70),
		floor = rgb(190, 160, 140),
		doorWidth = width,
		doorHeight = height,
		openFront = true,
	}, rng)
	local backZ = depth / 2 - WALL
	local sideX = width / 2 - WALL

	-- Forge and chimney in the back-left corner.
	local forge = floor * CFrame.new(-sideX + 2.6, 0, backZ - 2.4)
	Parts.quiet(
		Parts.block(
			model,
			"Forge",
			Vector3.new(4.6, 3, 4.2),
			forge * CFrame.new(0, 1.5, 0),
			rgb(176, 150, 170),
			Enum.Material.Brick
		)
	)
	local fire = Parts.block(
		model,
		"ForgeFire",
		Vector3.new(2.6, 0.6, 2.4),
		forge * CFrame.new(0, 3.1, -0.2),
		rgb(255, 130, 40),
		Enum.Material.Neon
	)
	Parts.soft(fire)
	Parts.light(fire, rgb(255, 150, 70), 16, 2)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Color = ColorSequence.new(rgb(255, 200, 90), rgb(255, 90, 40))
	sparks.LightEmission = 1
	sparks.Rate = 6
	sparks.Lifetime = NumberRange.new(0.5, 1)
	sparks.Speed = NumberRange.new(2, 4)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.Size = NumberSequence.new(0.2, 0)
	sparks.Parent = fire
	local chimneyHeight = height + FASCIA + 9
	local chimney = Parts.block(
		model,
		"Chimney",
		Vector3.new(2.4, chimneyHeight, 2.4),
		forge * CFrame.new(0, 3 + chimneyHeight / 2, 0.6),
		rgb(176, 150, 170),
		Enum.Material.Brick
	)
	Parts.quiet(chimney)
	local cap = Parts.block(
		model,
		"ChimneyCap",
		Vector3.new(3, 0.6, 3),
		forge * CFrame.new(0, 3 + chimneyHeight + 0.3, 0.6),
		rgb(130, 110, 130)
	)
	Parts.soft(cap)
	local smoke = Instance.new("Smoke")
	smoke.Color = rgb(235, 230, 240)
	smoke.Opacity = 0.12
	smoke.RiseVelocity = 4
	smoke.Size = 2
	smoke.Parent = cap

	-- Anvil.
	local anvil = floor * CFrame.new(1.5, 0, 1.5)
	Parts.quiet(
		Parts.block(
			model,
			"AnvilBase",
			Vector3.new(1.4, 1.6, 1.2),
			anvil * CFrame.new(0, 0.8, 0),
			rgb(90, 80, 100),
			Enum.Material.Metal
		)
	)
	Parts.quiet(
		Parts.block(
			model,
			"Anvil",
			Vector3.new(3, 0.9, 1.3),
			anvil * CFrame.new(0, 2, 0),
			rgb(140, 140, 160),
			Enum.Material.Metal
		)
	)
	-- Workbench along the right wall.
	desk(
		model,
		floor * CFrame.new(sideX - 1.6, 0, 1) * CFrame.Angles(0, math.pi / 2, 0),
		Vector3.new(7, 2.8, 2.6),
		rgb(196, 140, 96)
	)
	-- Tools hanging on the back wall.
	Parts.quiet(
		Parts.block(
			model,
			"ToolBoard",
			Vector3.new(7, 3.4, 0.3),
			floor * CFrame.new(3, 5.5, backZ - 0.3),
			Palette.LIGHT_WOOD,
			Enum.Material.WoodPlanks
		)
	)
	for index = 0, 2 do
		local x = 1 + index * 2
		Parts.soft(
			Parts.block(
				model,
				"ToolHandle",
				Vector3.new(0.3, 2.4, 0.3),
				floor * CFrame.new(x, 5.3, backZ - 0.6),
				Palette.WOOD
			)
		)
		Parts.soft(
			Parts.block(
				model,
				"ToolHead",
				Vector3.new(if index == 1 then 1.8 else 1.2, 0.6, 0.4),
				floor * CFrame.new(x, 6.5, backZ - 0.6),
				rgb(150, 150, 170),
				Enum.Material.Metal
			)
		)
	end
	-- Barrels.
	for index = 0, 1 do
		Parts.quiet(
			Parts.cylinder(
				model,
				"Barrel",
				2.6,
				2,
				floor * CFrame.new(sideX - 1.5 - index * 2.3, 1.3, backZ - 1.4),
				rgb(170, 110, 70),
				Enum.Material.WoodPlanks
			)
		)
	end
	Buildings.npcSpawn(model, "ferreira", floor * CFrame.new(-1, 0, -0.5))
	return model
end

-- The players' house: an enterable home with a bed, a table and a rug.
-- Workstations (bancada, fornalha...) are built inside it, around the
-- invisible Home marker.
function Buildings.casa(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	rng: Random
): Model
	local model, floor = Buildings.hall(parent, base, {
		name = "SuaCasa",
		label = "SUA CASA",
		width = width,
		depth = depth,
		height = 10,
		wall = rgb(214, 246, 214),
		trim = Palette.WHITE,
		roof = rgb(90, 160, 255),
		floor = rgb(226, 176, 128),
		doorWidth = 6,
		doorHeight = 8,
	}, rng)
	local backZ = depth / 2 - WALL
	local sideX = width / 2 - WALL
	-- Rug in the middle: the free space for workstations.
	Parts.quiet(
		Parts.cylinder(
			model,
			"Rug",
			0.1,
			math.min(width, depth) * 0.55,
			floor * CFrame.new(0, 0.06, 0),
			rgb(255, 190, 210),
			Enum.Material.Fabric
		)
	)
	-- Bed in the back-left corner.
	local bed = floor * CFrame.new(-sideX + 2.6, 0, backZ - 3.4)
	Parts.quiet(
		Parts.block(
			model,
			"Bed",
			Vector3.new(4.4, 1.4, 6.4),
			bed * CFrame.new(0, 0.7, 0),
			rgb(150, 110, 90),
			Enum.Material.Wood
		)
	)
	Parts.quiet(
		Parts.block(
			model,
			"Blanket",
			Vector3.new(4.2, 0.5, 4.4),
			bed * CFrame.new(0, 1.6, -0.9),
			rgb(120, 180, 255),
			Enum.Material.Fabric
		)
	)
	Parts.soft(
		Parts.ball(
			model,
			"Pillow",
			1.6,
			bed * CFrame.new(0, 1.8, 2.2),
			Palette.WHITE,
			Enum.Material.Fabric
		)
	)
	-- Table with a little lamp in the back-right corner.
	local tableSpot = floor * CFrame.new(sideX - 3, 0, backZ - 3)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Table",
			3,
			4.2,
			tableSpot * CFrame.new(0, 1.5, 0),
			rgb(240, 196, 150),
			Enum.Material.Wood
		)
	)
	Parts.soft(
		Parts.ball(model, "Vase", 1.1, tableSpot * CFrame.new(0, 3.5, 0), rgb(255, 150, 190))
	)

	-- A name floating over the roof, so the house is easy to find from
	-- the plaza and from farther away.
	local sign = model:FindFirstChild("Sign")
	if sign and sign:IsA("BasePart") then
		Parts.billboard(sign, "🏠 Sua Casa", 11, 12, 320)
	end

	local marker = Parts.marker(model, "HomeArea", floor * CFrame.new(0, 0.2, 0))
	marker:SetAttribute("Radius", math.min(width, depth) / 2 + 2)
	CollectionService:AddTag(marker, Tags.Home)
	return model
end

-- A closed, cosy house (not enterable). `base`: ground at the middle, the
-- door facing LookVector.
function Buildings.house(parent: Instance, base: CFrame, rng: Random, size: number): Model
	local model = Parts.model(nil, "Casa")
	local wall = Palette.WALLS[rng:NextInteger(1, #Palette.WALLS)]
	local roofColor = Palette.ROOFS[rng:NextInteger(1, #Palette.ROOFS)]
	local wallHeight = 8
	local half = size / 2
	Parts.quiet(
		Parts.block(
			model,
			"Plinth",
			Vector3.new(size + 1, 2.6, size + 1),
			base * CFrame.new(0, -0.9, 0),
			Palette.STONE,
			Enum.Material.Cobblestone
		)
	)
	local body = Parts.block(
		model,
		"Walls",
		Vector3.new(size, wallHeight, size),
		base * CFrame.new(0, 0.4 + wallHeight / 2, 0),
		wall
	)
	Parts.quiet(body)
	local top = 0.4 + wallHeight
	gableRoof(model, base, size, size, top, roofColor)
	-- Door, windows, chimney, flower boxes.
	Parts.quiet(
		Parts.block(
			model,
			"Door",
			Vector3.new(3, 5.4, 0.4),
			base * CFrame.new(0, 0.4 + 2.7, -half - 0.1),
			roofColor:Lerp(rgb(90, 60, 50), 0.35)
		)
	)
	Parts.soft(
		Parts.ball(
			model,
			"DoorKnob",
			0.4,
			base * CFrame.new(0.9, 0.4 + 2.6, -half - 0.35),
			rgb(255, 210, 80),
			Enum.Material.Metal
		)
	)
	for side = -1, 1, 2 do
		local spot = base * CFrame.new(side * half * 0.55, 0.4 + 4.6, -half + 0.4)
		window(model, spot)
		flowerBox(model, spot * CFrame.new(0, -2.2, -0.9), rng)
		window(
			model,
			base * CFrame.new(side * (half - 0.4), 0.4 + 4.6, 0) * CFrame.Angles(0, math.pi / 2, 0)
		)
	end
	local chimneySpot = base * CFrame.new(half * 0.45, top, half * 0.3)
	Parts.quiet(
		Parts.block(
			model,
			"Chimney",
			Vector3.new(1.6, 9, 1.6),
			chimneySpot * CFrame.new(0, 4, 0),
			rgb(200, 150, 140),
			Enum.Material.Brick
		)
	)
	local cap = Parts.block(
		model,
		"ChimneyCap",
		Vector3.new(2.1, 0.5, 2.1),
		chimneySpot * CFrame.new(0, 8.7, 0),
		rgb(150, 110, 120)
	)
	Parts.soft(cap)
	if rng:NextNumber() < 0.6 then
		local smoke = Instance.new("Smoke")
		smoke.Color = rgb(240, 240, 248)
		smoke.Opacity = 0.08
		smoke.RiseVelocity = 3
		smoke.Size = 1.2
		smoke.Parent = cap
	end
	model.PrimaryPart = body
	model.Parent = parent
	return model
end

return Buildings
