--!strict
-- The village at latitude 0, longitude 0: the plaza with its fountain and
-- the VillageCenter marker, the spawn, the four buildings you can enter,
-- the houses, lamps, benches, a signpost, the bridge over the river, the
-- star fruit trees and the spots where the child and the ranger wait.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local Buildings = require(script.Parent:WaitForChild("Buildings"))
local Flora = require(script.Parent:WaitForChild("Flora"))
local Heightmap = require(script.Parent:WaitForChild("Heightmap"))
local Palette = require(script.Parent:WaitForChild("Palette"))
local Parts = require(script.Parent:WaitForChild("Parts"))
local Pickups = require(script.Parent:WaitForChild("Pickups"))
local Placement = require(script.Parent:WaitForChild("Placement"))
local VillagePlan = require(script.Parent:WaitForChild("VillagePlan"))

local Village = {}

local rgb = Palette.rgb
local polar = VillagePlan.polar
local INK = rgb(90, 70, 140)

-- A CFrame on the real ground at a plan point: up away from the Earth's
-- centre, looking along `facing` (a plan vector).
local function frameAt(at: Vector2, facing: Vector2): CFrame
	local ground = Placement.villageGround(at)
	local up = ground.up
	local heading = if facing.Magnitude > 1e-6 then facing.Unit else Vector2.new(0, 1)
	local ahead = VillagePlan.directionOf(at + heading * 4)
	local forward = (ahead - up * ahead:Dot(up)).Unit
	return CFrame.fromMatrix(ground.position, up:Cross(-forward), up, -forward)
end
Village.frameAt = frameAt

local function fountain(parent: Instance, base: CFrame)
	local model = Parts.model(parent, "Fonte")
	local stone = rgb(236, 228, 245)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Basin",
			2.4,
			14,
			base * CFrame.new(0, 0.7, 0),
			stone,
			Enum.Material.Marble
		)
	)
	local water = Parts.cylinder(
		model,
		"Water",
		0.3,
		12.6,
		base * CFrame.new(0, 1.85, 0),
		Palette.WATER_PART,
		Enum.Material.Glass
	)
	water.Transparency = 0.25
	Parts.soft(water)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Pillar",
			5.4,
			2.2,
			base * CFrame.new(0, 4.2, 0),
			stone,
			Enum.Material.Marble
		)
	)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Bowl",
			1,
			5.5,
			base * CFrame.new(0, 6.6, 0),
			stone,
			Enum.Material.Marble
		)
	)
	local bowlWater = Parts.cylinder(
		model,
		"BowlWater",
		0.2,
		4.7,
		base * CFrame.new(0, 7.12, 0),
		Palette.WATER_PART,
		Enum.Material.Glass
	)
	bowlWater.Transparency = 0.25
	Parts.soft(bowlWater)
	local crown = Parts.ball(model, "Crown", 1.6, base * CFrame.new(0, 7.8, 0), rgb(255, 170, 210))
	Parts.soft(crown)

	-- Water drops shooting up and falling back into the basin.
	local nozzle = Instance.new("Attachment")
	nozzle.Name = "Nozzle"
	nozzle.Position = Vector3.new(0, 0.7, 0)
	nozzle.Parent = crown
	local spray = Instance.new("ParticleEmitter")
	spray.Name = "Spray"
	spray.Color = ColorSequence.new(rgb(200, 240, 255), rgb(120, 210, 255))
	spray.LightEmission = 0.3
	spray.Rate = 45
	spray.Lifetime = NumberRange.new(1, 1.3)
	spray.Speed = NumberRange.new(9, 11)
	spray.SpreadAngle = Vector2.new(18, 18)
	spray.Acceleration = -base.UpVector * 22
	spray.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	spray.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.8, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	spray.Parent = nozzle
end

local function spawnPad(parent: Instance, base: CFrame)
	local pad = Instance.new("SpawnLocation")
	pad.Name = "EarthSpawn"
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.8, 8, 8)
	-- The cylinder's axis (X) turned to point up; LookVector stays toward
	-- the fountain, so players arrive looking at it.
	pad.CFrame = base * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.pi / 2)
	pad.Anchored = true
	pad.Neutral = true
	pad.Duration = 0
	pad.Color = rgb(255, 196, 226)
	pad.Material = Enum.Material.SmoothPlastic
	pad.TopSurface = Enum.SurfaceType.Smooth
	pad.BottomSurface = Enum.SurfaceType.Smooth
	pad.CastShadow = false
	pad.Parent = parent
	Parts.count += 1
end

local function bench(parent: Instance, base: CFrame)
	local model = Parts.model(parent, "Banco")
	local wood = rgb(236, 170, 120)
	Parts.quiet(
		Parts.block(
			model,
			"Seat",
			Vector3.new(4.6, 0.4, 1.6),
			base * CFrame.new(0, 1.6, 0),
			wood,
			Enum.Material.WoodPlanks
		)
	)
	Parts.quiet(
		Parts.block(
			model,
			"Back",
			Vector3.new(4.6, 1.4, 0.3),
			base * CFrame.new(0, 2.6, 0.75) * CFrame.Angles(0.2, 0, 0),
			wood,
			Enum.Material.WoodPlanks
		)
	)
	for side = -1, 1, 2 do
		Parts.quiet(
			Parts.block(
				model,
				"Leg",
				Vector3.new(0.4, 1.5, 1.3),
				base * CFrame.new(side * 1.9, 0.75, 0),
				Palette.WHITE
			)
		)
	end
end

local function lamp(parent: Instance, base: CFrame)
	local model = Parts.model(parent, "Poste")
	local metal = rgb(130, 120, 170)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Post",
			7,
			0.5,
			base * CFrame.new(0, 3.5, 0),
			metal,
			Enum.Material.Metal
		)
	)
	local bulb = Parts.ball(
		model,
		"Bulb",
		1.5,
		base * CFrame.new(0, 7.4, 0),
		Palette.WARM_LIGHT,
		Enum.Material.Neon
	)
	Parts.soft(bulb)
	Parts.light(bulb, Palette.WARM_LIGHT, 16, 1.2)
	Parts.soft(
		Parts.cylinder(
			model,
			"Cap",
			0.4,
			1.8,
			base * CFrame.new(0, 8.25, 0),
			metal,
			Enum.Material.Metal
		)
	)
end

type Arrow = { label: string, to: Vector2, color: Color3 }

-- A post with arrow boards pointing along the main paths.
local function signpost(parent: Instance, at: Vector2, arrows: { Arrow })
	local model = Parts.model(parent, "Placa")
	local base = frameAt(at, Vector2.new(0, 1))
	Parts.quiet(
		Parts.cylinder(
			model,
			"Post",
			7.4,
			0.6,
			base * CFrame.new(0, 3.5, 0),
			Palette.WOOD,
			Enum.Material.Wood
		)
	)
	for index, arrow in arrows do
		local frame = frameAt(at, arrow.to - at)
		local height = 6.3 - (index - 1) * 1.5
		local board = Parts.block(
			model,
			"Arrow",
			Vector3.new(0.3, 1.1, 5),
			frame * CFrame.new(0, height, -2.6),
			arrow.color
		)
		Parts.quiet(board)
		Parts.sign(board, Enum.NormalId.Left, arrow.label, INK)
		Parts.sign(board, Enum.NormalId.Right, arrow.label, INK)
		-- The arrow's head: two wedges meeting at the tip.
		for side = -1, 1, 2 do
			local tip = Parts.wedge(
				model,
				"Tip",
				Vector3.new(0.3, 0.75, 1),
				frame
					* CFrame.new(0, height + side * 0.375, -5.6)
					* CFrame.Angles(0, 0, if side < 0 then math.pi else 0),
				arrow.color
			)
			Parts.quiet(tip)
		end
	end
end

-- The arched bridge where the east path crosses the river. The crossing
-- is found from the heightmap, so it follows the river if the map moves.
local function bridge(parent: Instance)
	local a = polar(90, 17)
	local b = VillagePlan.EAST_PATH_END
	local length = (b - a).Magnitude
	local heading = (b - a).Unit
	-- The longest wet stretch along the path.
	local bestFirst, bestLast = -1, -2
	local runStart = -1
	for s = 0, math.floor(length) do
		local wet = Heightmap.isWet(VillagePlan.directionOf(a + heading * s))
		if wet and runStart < 0 then
			runStart = s
		elseif not wet and runStart >= 0 then
			if s - 1 - runStart > bestLast - bestFirst then
				bestFirst, bestLast = runStart, s - 1
			end
			runStart = -1
		end
	end
	local lastStep = math.floor(length)
	if runStart >= 0 and lastStep - runStart > bestLast - bestFirst then
		bestFirst, bestLast = runStart, lastStep
	end
	if bestFirst < 0 then
		warn("[Earth] the east path does not cross the river: no bridge")
		return
	end

	local center = Placement.center()
	-- Cross the river straight (across its flow) at the path's crossing,
	-- from dry bank to dry bank.
	local crossing = VillagePlan.directionOf(a + heading * ((bestFirst + bestLast) / 2))
	local nearest: Heightmap.RiverPoint? = nil
	local nearestDot = -2
	for _, river in Heightmap.riverPoints(2) do
		local dot = river.direction:Dot(crossing)
		if dot > nearestDot then
			nearest, nearestDot = river, dot
		end
	end
	local across = if nearest
		then nearest.direction:Cross(nearest.along).Unit
		else VillagePlan.directionOf(a + heading):Cross(crossing).Unit
	local middle = if nearest then nearest.direction else crossing
	local reach = if nearest then nearest.halfWidth + 3 else (bestLast - bestFirst) / 2 + 3
	local function bank(side: number): Placement.Ground
		local distance = reach
		local ground = Placement.ground(Placement.offset(middle, across * side, distance))
		for _ = 1, 12 do
			if ground.waterDepth <= 0 then
				break
			end
			distance += 1.5
			ground = Placement.ground(Placement.offset(middle, across * side, distance))
		end
		return ground
	end
	local fromGround, toGround = bank(-1), bank(1)
	-- Both ends at the height of the higher bank, a little above it.
	local height =
		math.max((fromGround.position - center).Magnitude, (toGround.position - center).Magnitude)
	local from = center + (fromGround.position - center).Unit * height
	local to = center + (toGround.position - center).Unit * height
	-- Ramps down to each bank, so you can walk on and off.
	for _, ends in { { fromGround.position, from }, { toGround.position, to } } do
		if (ends[2] - ends[1]).Magnitude > 0.5 then
			local mid = (ends[1] + ends[2]) / 2
			Parts.quiet(
				Parts.block(
					parent,
					"Rampa",
					Vector3.new(7, 0.6, (ends[2] - ends[1]).Magnitude + 1),
					CFrame.lookAt(mid, ends[2], (mid - center).Unit),
					rgb(240, 196, 150),
					Enum.Material.WoodPlanks
				)
			)
		end
	end
	local span = (to - from).Magnitude
	local segments = math.max(4, math.ceil(span / 3))
	local arch = math.clamp(span * 0.12, 2, 4)
	local function point(t: number): Vector3
		local p = from:Lerp(to, t)
		return p + (p - center).Unit * (0.35 + arch * 4 * t * (1 - t))
	end

	local model = Parts.model(parent, "Ponte")
	local deck = rgb(240, 196, 150)
	local rail = rgb(255, 160, 200)
	for k = 0, segments - 1 do
		local q0, q1 = point(k / segments), point((k + 1) / segments)
		local mid = (q0 + q1) / 2
		local forward = (q1 - q0).Unit
		local right = forward:Cross((mid - center).Unit).Unit
		local up = right:Cross(forward)
		Parts.quiet(
			Parts.block(
				model,
				"Deck",
				Vector3.new(7, 0.6, (q1 - q0).Magnitude + 0.35),
				CFrame.fromMatrix(mid, right, up, -forward),
				if k % 2 == 0 then deck else deck:Lerp(Palette.WHITE, 0.3),
				Enum.Material.WoodPlanks
			)
		)
	end
	local tops: { { Vector3 } } = { {}, {} }
	for k = 0, segments do
		local t = k / segments
		local q = point(t)
		local radial = (q - center).Unit
		local forward = (point(math.min(t + 0.02, 1)) - point(math.max(t - 0.02, 0))).Unit
		local right = forward:Cross(radial).Unit
		for index, side in { -1, 1 } do
			local foot = q + right * (side * 3.2)
			local top = foot + radial * 2.6
			Parts.quiet(Parts.beam(model, "Post", foot - radial * 0.3, top, 0.45, Palette.WHITE))
			table.insert(tops[index], top)
			if k == 0 or k == segments then
				Parts.soft(Parts.ball(model, "Knob", 0.9, CFrame.new(top), rail))
			end
		end
	end
	for _, row in tops do
		for k = 1, #row - 1 do
			Parts.quiet(Parts.beam(model, "Rail", row[k], row[k + 1], 0.35, rail))
		end
	end
	Placement.keepOut((from + to) / 2 - center, span / 2 + 4)
end

-- The ranger waits beside the valley path, at the edge of the forest.
local function rangerPost(parent: Instance)
	local a = polar(295, 17)
	local along = (VillagePlan.VALLEY_PATH_END - a).Unit
	local side = Vector2.new(along.Y, -along.X) -- right of the path, toward the forest
	local spot = VillagePlan.RANGER + side * 6.5
	Buildings.npcSpawn(parent, "guarda_florestal", frameAt(spot, -spot.Unit))
	Placement.keepOut(VillagePlan.directionOf(spot), 4)

	local model = Parts.model(parent, "PostoDoGuarda")
	local signSpot = VillagePlan.RANGER + side * 5.5 + along * 5
	local base = frameAt(signSpot, -side)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Post",
			5,
			0.5,
			base * CFrame.new(-2, 2.5, 0),
			Palette.WOOD,
			Enum.Material.Wood
		)
	)
	Parts.quiet(
		Parts.cylinder(
			model,
			"Post",
			5,
			0.5,
			base * CFrame.new(2, 2.5, 0),
			Palette.WOOD,
			Enum.Material.Wood
		)
	)
	local board = Parts.block(
		model,
		"Board",
		Vector3.new(5.6, 2, 0.3),
		base * CFrame.new(0, 4.2, 0),
		Palette.LIGHT_WOOD
	)
	Parts.quiet(board)
	Parts.sign(board, Enum.NormalId.Front, "🌲 Guarda Florestal 🦊", INK)
	Parts.sign(board, Enum.NormalId.Back, "🌲 Floresta e Vale 🌸", INK)
	Placement.keepOut(VillagePlan.directionOf(signSpot), 4)
	lamp(model, frameAt(VillagePlan.RANGER + side * 4.5 - along * 3, -side))
end

-- Builds the village. Returns the CFrames of the fruit trees' bases (sticks
-- fall under them).
-- The spawn goes in `spawnParent` (the Earth's model); everything else in
-- `decorations`, and the fruit in `pickups`.
function Village.build(
	spawnParent: Instance,
	decorations: Instance,
	pickups: Instance,
	rng: Random
): { CFrame }
	local folder = Parts.folder(decorations, "Vila")

	-- The plaza: fountain, VillageCenter, spawn, benches, lamps, signpost.
	local center = frameAt(VillagePlan.FOUNTAIN, Vector2.new(0, -1))
	fountain(folder, center)
	local marker = Parts.marker(folder, "VillageCenter", center * CFrame.new(0, 0.1, 0))
	CollectionService:AddTag(marker, Tags.VillageCenter)
	spawnPad(spawnParent, frameAt(VillagePlan.SPAWN, VillagePlan.FOUNTAIN - VillagePlan.SPAWN))
	for _, bearing in { 60, 120, 240, 300 } do
		local at = polar(bearing, 14)
		bench(folder, frameAt(at, -at))
	end
	for index = 0, 7 do
		local at = polar(22.5 + index * 45, 19)
		lamp(folder, frameAt(at, -at))
	end
	signpost(folder, polar(145, 16), {
		{
			label = "⛰️ Rio e Montanhas",
			to = VillagePlan.EAST_PATH_END,
			color = rgb(190, 230, 255),
		},
		{ label = "🏖️ Praia", to = VillagePlan.SOUTH_PATH_END, color = rgb(255, 236, 170) },
		{
			label = "🌲 Floresta e Vale",
			to = VillagePlan.VALLEY_PATH_END,
			color = rgb(196, 240, 190),
		},
	})

	-- The child plays near the spawn, with a beach ball.
	Buildings.npcSpawn(
		folder,
		"crianca",
		frameAt(VillagePlan.CHILD, VillagePlan.SPAWN - VillagePlan.CHILD)
	)
	local toy = Parts.ball(
		folder,
		"Bola",
		1.8,
		frameAt(VillagePlan.CHILD + Vector2.new(-2.5, 1.5), Vector2.new(0, 1))
			* CFrame.new(0, 0.9, 0),
		rgb(255, 120, 150)
	)
	Parts.quiet(toy)

	-- Buildings and houses face the fountain.
	for _, building in VillagePlan.BUILDINGS do
		local base = frameAt(building.at, VillagePlan.facing(building.at))
		if building.kind == "escola" then
			Buildings.escola(folder, base, building.width, building.depth, rng)
		elseif building.kind == "biblioteca" then
			Buildings.biblioteca(folder, base, building.width, building.depth, rng)
		elseif building.kind == "universidade" then
			Buildings.universidade(folder, base, building.width, building.depth, rng)
		elseif building.kind == "oficina" then
			Buildings.oficina(folder, base, building.width, building.depth, rng)
		elseif building.kind == "casa" then
			Buildings.casa(folder, base, building.width, building.depth, rng)
		end
	end
	for _, at in VillagePlan.HOUSES do
		Buildings.house(folder, frameAt(at, VillagePlan.facing(at)), rng, VillagePlan.HOUSE_SIZE)
	end

	bridge(folder)
	rangerPost(folder)

	-- Star fruit trees around the village, with fruit to pick.
	local trees: { CFrame } = {}
	for _, at in VillagePlan.FRUIT_TREES do
		local ground = Placement.villageGround(at)
		if ground.waterDepth == 0 then
			local base = Placement.standing(ground, rng:NextNumber(0, 2 * math.pi), 0.3, 0.8)
			local _, spots = Flora.fruitTree(folder, base, rng)
			for _, spot in spots do
				Pickups.fruit(pickups, spot)
			end
			Placement.reserve(ground.position, 5)
			table.insert(trees, base)
		end
	end
	return trees
end

return Village
