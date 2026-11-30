--!strict
-- Cute part models for the crafting stations a player builds: the
-- workbench, the furnace, the laboratory and the launch pad.
--
-- Each model is built around the origin with its base at Y = 0, so
-- PivotTo(groundCFrame) stands it on the ground. The part called "Main"
-- carries the "Usar" prompt.

local StationModels = {}

local WOOD = Color3.fromRGB(196, 140, 90)
local DARK_WOOD = Color3.fromRGB(140, 95, 60)
local STONE = Color3.fromRGB(170, 165, 175)
local DARK_STONE = Color3.fromRGB(110, 105, 120)
local WHITE = Color3.fromRGB(245, 245, 255)
local CONCRETE = Color3.fromRGB(200, 200, 210)

local function addPart(
	model: Model,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	solid: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = solid == true
	part.CanTouch = false
	part.CastShadow = solid == true
	part.Parent = model
	return part
end

-- A cylinder standing up (Roblox cylinders run along X).
local function upright(position: Vector3): CFrame
	return CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
end

local function legs(model: Model, width: number, depth: number, height: number, color: Color3)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			addPart(
				model,
				"Leg",
				Enum.PartType.Block,
				Vector3.new(0.5, height, 0.5),
				CFrame.new(x * (width / 2 - 0.4), height / 2, z * (depth / 2 - 0.4)),
				color,
				Enum.Material.Wood
			)
		end
	end
end

local function workbench(model: Model)
	legs(model, 6, 3.4, 2.6, DARK_WOOD)
	addPart(
		model,
		"Main",
		Enum.PartType.Block,
		Vector3.new(6, 0.6, 3.4),
		CFrame.new(0, 2.9, 0),
		WOOD,
		Enum.Material.Wood,
		true
	)
	-- A hammer and a saw lying on top.
	addPart(
		model,
		"Handle",
		Enum.PartType.Block,
		Vector3.new(0.3, 0.3, 1.8),
		CFrame.new(-1.5, 3.35, 0.2),
		DARK_WOOD,
		Enum.Material.Wood
	)
	addPart(
		model,
		"HammerHead",
		Enum.PartType.Block,
		Vector3.new(0.9, 0.5, 0.5),
		CFrame.new(-1.5, 3.45, -0.8),
		STONE,
		Enum.Material.Metal
	)
	addPart(
		model,
		"Saw",
		Enum.PartType.Block,
		Vector3.new(2, 0.1, 0.9),
		CFrame.new(1.4, 3.25, 0.3),
		Color3.fromRGB(210, 215, 230),
		Enum.Material.Metal
	)
	addPart(
		model,
		"Box",
		Enum.PartType.Block,
		Vector3.new(1.2, 0.9, 1),
		CFrame.new(2.2, 3.65, -1),
		Color3.fromRGB(255, 120, 120)
	)
end

local function furnace(model: Model)
	addPart(
		model,
		"Main",
		Enum.PartType.Block,
		Vector3.new(4.4, 4, 4),
		CFrame.new(0, 2, 0),
		STONE,
		Enum.Material.Cobblestone,
		true
	)
	addPart(
		model,
		"Mouth",
		Enum.PartType.Block,
		Vector3.new(2.2, 1.8, 0.2),
		CFrame.new(0, 1.5, -2.02),
		Color3.fromRGB(40, 30, 40)
	)
	local glow = addPart(
		model,
		"Glow",
		Enum.PartType.Block,
		Vector3.new(1.8, 1, 0.1),
		CFrame.new(0, 1.1, -2.1),
		Color3.fromRGB(255, 140, 40),
		Enum.Material.Neon
	)
	local chimney = addPart(
		model,
		"Chimney",
		Enum.PartType.Cylinder,
		Vector3.new(2.4, 1.2, 1.2),
		upright(Vector3.new(1.2, 5.1, 1.2)),
		DARK_STONE,
		Enum.Material.Slate
	)
	addPart(
		model,
		"Roof",
		Enum.PartType.Block,
		Vector3.new(4.8, 0.4, 4.4),
		CFrame.new(0, 4.2, 0),
		DARK_STONE,
		Enum.Material.Slate
	)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Brightness = 2
	light.Range = 14
	light.Parent = glow

	-- Particles follow the parts' own "up", so they look right anywhere on
	-- a round planet (Fire and Smoke always rise along world Y).
	local flames = Instance.new("ParticleEmitter")
	flames.Name = "Flames"
	flames.EmissionDirection = Enum.NormalId.Top
	flames.Rate = 12
	flames.Lifetime = NumberRange.new(0.4, 0.8)
	flames.Speed = NumberRange.new(1.5, 3)
	flames.SpreadAngle = Vector2.new(20, 20)
	flames.Size = NumberSequence.new(0.6, 0)
	flames.LightEmission = 1
	flames.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110), Color3.fromRGB(255, 110, 40))
	flames.Parent = glow

	-- Puffs of smoke from the chimney (its local X is up, see `upright`).
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.EmissionDirection = Enum.NormalId.Right
	smoke.Rate = 2
	smoke.Lifetime = NumberRange.new(2, 3)
	smoke.Speed = NumberRange.new(2, 3)
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.Size = NumberSequence.new(0.8, 2.2)
	smoke.Transparency = NumberSequence.new(0.4, 1)
	smoke.Color = ColorSequence.new(Color3.fromRGB(235, 235, 245))
	smoke.Parent = chimney
end

local function laboratory(model: Model)
	legs(model, 6, 3.4, 2.6, Color3.fromRGB(150, 160, 190))
	addPart(
		model,
		"Main",
		Enum.PartType.Block,
		Vector3.new(6, 0.5, 3.4),
		CFrame.new(0, 2.85, 0),
		WHITE,
		Enum.Material.SmoothPlastic,
		true
	)
	local colors = {
		Color3.fromRGB(255, 120, 200),
		Color3.fromRGB(120, 220, 255),
		Color3.fromRGB(150, 255, 140),
	}
	for index, color in colors do
		local x = -2.2 + (index - 1) * 1.1
		addPart(
			model,
			"Flask",
			Enum.PartType.Cylinder,
			Vector3.new(1.2, 0.7, 0.7),
			upright(Vector3.new(x, 3.7, -0.6)),
			WHITE,
			Enum.Material.Glass
		).Transparency =
			0.5
		addPart(
			model,
			"Liquid",
			Enum.PartType.Ball,
			Vector3.one * 0.6,
			CFrame.new(x, 3.5, -0.6),
			color,
			Enum.Material.Neon
		)
	end
	-- A little computer screen.
	addPart(
		model,
		"Screen",
		Enum.PartType.Block,
		Vector3.new(1.8, 1.3, 0.2),
		CFrame.new(1.6, 3.8, 0.6),
		Color3.fromRGB(60, 60, 90)
	)
	addPart(
		model,
		"Display",
		Enum.PartType.Block,
		Vector3.new(1.5, 1, 0.05),
		CFrame.new(1.6, 3.8, 0.48),
		Color3.fromRGB(110, 255, 210),
		Enum.Material.Neon
	)
end

local function launchPad(model: Model)
	addPart(
		model,
		"Main",
		Enum.PartType.Cylinder,
		Vector3.new(1, 14, 14),
		upright(Vector3.new(0, 0.5, 0)),
		CONCRETE,
		Enum.Material.Concrete,
		true
	)
	addPart(
		model,
		"Ring",
		Enum.PartType.Cylinder,
		Vector3.new(1.05, 10, 10),
		upright(Vector3.new(0, 0.52, 0)),
		Color3.fromRGB(255, 205, 90),
		Enum.Material.SmoothPlastic
	)
	-- Scaffold tower.
	addPart(
		model,
		"Tower",
		Enum.PartType.Block,
		Vector3.new(1, 12, 1),
		CFrame.new(5, 7, 0),
		Color3.fromRGB(255, 120, 120),
		Enum.Material.Metal,
		true
	)
	addPart(
		model,
		"Arm",
		Enum.PartType.Block,
		Vector3.new(3, 0.5, 0.5),
		CFrame.new(3.6, 10, 0),
		Color3.fromRGB(255, 120, 120),
		Enum.Material.Metal
	)
	-- A small cute rocket waiting for its parts.
	addPart(
		model,
		"Body",
		Enum.PartType.Cylinder,
		Vector3.new(6, 2.4, 2.4),
		upright(Vector3.new(0, 4, 0)),
		WHITE,
		Enum.Material.SmoothPlastic
	)
	addPart(
		model,
		"Nose",
		Enum.PartType.Ball,
		Vector3.one * 2.4,
		CFrame.new(0, 7, 0),
		Color3.fromRGB(255, 150, 200),
		Enum.Material.SmoothPlastic
	)
	addPart(
		model,
		"Window",
		Enum.PartType.Ball,
		Vector3.one * 0.9,
		CFrame.new(0, 5, -1.05),
		Color3.fromRGB(120, 200, 255),
		Enum.Material.Glass
	)
	for index = 0, 2 do
		local angle = math.rad(index * 120)
		addPart(
			model,
			"Fin",
			Enum.PartType.Block,
			Vector3.new(0.3, 1.6, 1.4),
			CFrame.Angles(0, angle, 0) * CFrame.new(0, 1.8, 1.3),
			Color3.fromRGB(150, 120, 255)
		)
	end
end

local BUILDERS: { [string]: (Model) -> () } = {
	bancada = workbench,
	fornalha = furnace,
	laboratorio = laboratory,
	estaleiro = launchPad,
}

local LABEL_ICONS: { [string]: string } = {
	bancada = "🔨",
	fornalha = "🔥",
	laboratorio = "🧪",
	estaleiro = "🚀",
}

-- A floating name over the station: "🔥 Fornalha de Ana".
local function addLabel(model: Model, text: string, height: number)
	local main = model:FindFirstChild("Main")
	if not main or not main:IsA("BasePart") then
		return
	end
	-- An attachment above the model keeps the label over it on any side of
	-- the planet (the model is still at the origin, base at Y = 0).
	local anchor = Instance.new("Attachment")
	anchor.Name = "NameTagAnchor"
	anchor.Parent = main
	anchor.WorldPosition = Vector3.new(0, height, 0)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NameTag"
	billboard.Size = UDim2.fromOffset(200, 36)
	billboard.Adornee = anchor
	billboard.MaxDistance = 45
	billboard.LightInfluence = 0
	billboard.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = billboard
	billboard.Parent = main
end

-- Builds a station model for `stationId` ("bancada", "fornalha",
-- "laboratorio" or "estaleiro"); `title` is shown above it.
function StationModels.build(stationId: string, title: string): Model
	local model = Instance.new("Model")
	model.Name = stationId
	local builder = BUILDERS[stationId] or workbench
	builder(model)
	model.WorldPivot = CFrame.identity
	local _, size = model:GetBoundingBox()
	addLabel(model, `{LABEL_ICONS[stationId] or "🛠️"} {title}`, size.Y + 1.5)
	return model
end

return StationModels
