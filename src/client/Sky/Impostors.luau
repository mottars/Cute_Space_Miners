--!strict
-- Small stand-ins ("impostors") for far-away bodies. Roblox does not draw
-- the real bodies well across tens of thousands of studs, so each far body
-- gets a copy a few thousand studs from the camera, in its true direction
-- and with its true apparent size (never smaller than a dot). The copy hides
-- when the real body is close enough to be seen. Client only, and never
-- collides or blocks raycasts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))

local Impostors = {}

local BUILD_RADIUS = 50 -- studs: copies are built at this radius, then scaled
local MIN_ANGLE = 0.0035 -- radians: smallest apparent radius
local SHOW_REAL = 2800 -- studs past the visual radius where the real body takes over
Impostors.SHOW_REAL = SHOW_REAL
local LABEL_ANGLE = math.rad(3)
local RESCALE = 0.01 -- rescale when the size changes more than this fraction

type Impostor = {
	id: string,
	model: Model,
	center: Vector3,
	radius: number,
	visual: number,
	rotation: CFrame,
	scale: number,
	label: BillboardGui,
	shown: boolean,
}

local impostors: { Impostor } = {}
local folder: Folder? = nil
local labelled: Impostor? = nil
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function part(
	parent: Instance,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Neon keeps far bodies readable whatever the light; darken it a little so
-- it does not bloom.
local function glowColor(color: Color3, factor: number): Color3
	return Color3.new(color.R * factor, color.G * factor, color.B * factor)
end

local function shellOf(parent: Instance, scale: number, color: Color3, transparency: number)
	part(
		parent,
		Enum.PartType.Ball,
		Vector3.one * BUILD_RADIUS * 2 * scale,
		CFrame.new(),
		color,
		Enum.Material.Neon,
		transparency
	)
end

-- Thin blocks around a circle in the XZ plane (the body's equator).
local function ringOf(
	parent: Instance,
	inner: number,
	outer: number,
	color: Color3,
	transparency: number
)
	local segments = 40
	local length = 2 * outer * math.tan(math.pi / segments)
	for index = 0, segments - 1 do
		local cframe = CFrame.Angles(0, index / segments * 2 * math.pi, 0)
			* CFrame.new((inner + outer) / 2, 0, 0)
		part(
			parent,
			Enum.PartType.Block,
			Vector3.new(math.max(outer - inner, 0.05), 0.05, length),
			cframe,
			color,
			Enum.Material.Neon,
			transparency
		)
	end
end

-- A stripe around the equator at a height (fraction of the radius).
local function beltOf(parent: Instance, height: number, width: number, color: Color3)
	local across = math.sqrt(1 - height * height) * BUILD_RADIUS * 2 + 0.3
	part(
		parent,
		Enum.PartType.Cylinder,
		Vector3.new(width * BUILD_RADIUS, across, across),
		CFrame.new(0, height * BUILD_RADIUS, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		Enum.Material.Neon
	)
end

local function vectorAttribute(instance: Instance, name: string, fallback: Vector3): Vector3
	local value = instance:GetAttribute(name)
	if typeof(value) == "Vector3" and value.Magnitude > 0.5 then
		return value.Unit
	end
	return fallback
end

local function build(bodyModel: Model): Impostor?
	local id = bodyModel.Name
	local data = GameData.bodies[id]
	local center = bodyModel.PrimaryPart
	if not data or not center then
		return nil
	end
	local radius = data.radius
	local k = BUILD_RADIUS / radius
	-- Earth's frame comes from the contract: north pole +X, village +Y.
	local axis = vectorAttribute(bodyModel, "Axis", Vector3.xAxis)
	local front = vectorAttribute(bodyModel, "Front", Vector3.yAxis)
	local visualValue = bodyModel:GetAttribute("VisualRadius")
	local visual = if typeof(visualValue) == "number" then visualValue else radius

	local surface = GameData.bodyColor(id)
	local accent = GameData.bodyColor(id, "accent")
	local atmosphere = (data.colors :: any).atmosphere
	local model = Instance.new("Model")
	model.Name = id
	local core = part(
		model,
		Enum.PartType.Ball,
		Vector3.one * BUILD_RADIUS * 2,
		CFrame.new(),
		glowColor(if id == "earth" then accent else surface, if id == "sun" then 1 else 0.7),
		Enum.Material.Neon
	)
	model.PrimaryPart = core

	if id == "sun" then
		shellOf(model, 1.25, Color3.fromRGB(255, 190, 80), 0.55)
		shellOf(model, 1.7, Color3.fromRGB(255, 150, 60), 0.82)
		shellOf(model, 2.4, Color3.fromRGB(255, 130, 60), 0.93)
	elseif id == "jupiter" or id == "saturn" then
		local belt = glowColor(accent, 0.65)
		beltOf(model, 0.22, 0.16, belt)
		beltOf(model, -0.24, 0.16, belt)
		if id == "jupiter" then
			beltOf(model, 0.5, 0.1, belt)
			beltOf(model, -0.5, 0.1, belt)
		else
			ringOf(model, 1250 * k, 1900 * k, glowColor(Color3.fromRGB(230, 210, 170), 0.75), 0.2)
			ringOf(model, 1960 * k, 2250 * k, glowColor(Color3.fromRGB(205, 190, 160), 0.7), 0.35)
		end
	elseif id == "uranus" then
		ringOf(model, 805 * k, 820 * k, Color3.fromRGB(110, 115, 125), 0.4)
	elseif id == "earth" then
		beltOf(model, 0.15, 0.25, glowColor(surface, 0.7))
		beltOf(model, -0.35, 0.2, glowColor(surface, 0.6))
	elseif id == "comet" then
		shellOf(model, 3, glowColor(accent, 0.9), 0.75)
		shellOf(model, 5, glowColor(accent, 0.8), 0.9)
	elseif id == "mothership" then
		ringOf(model, 1.05 * BUILD_RADIUS, 1.25 * BUILD_RADIUS, glowColor(accent, 1), 0.2)
	end
	if typeof(atmosphere) == "table" and id ~= "jupiter" and id ~= "saturn" then
		shellOf(model, 1.08, GameData.bodyColor(id, "atmosphere"), 0.75)
	end

	-- The name, shown when you look straight at a far body.
	local label = Instance.new("BillboardGui")
	label.Name = "Name"
	label.Size = UDim2.fromOffset(220, 40)
	label.ExtentsOffset = Vector3.new(0, 1.2, 0)
	label.AlwaysOnTop = true
	label.LightInfluence = 0
	label.Enabled = false
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Text = data.name
	text.Parent = label
	label.Parent = core

	local east = axis:Cross(front)
	return {
		id = id,
		model = model,
		center = center.Position,
		radius = radius,
		visual = visual,
		rotation = CFrame.fromMatrix(Vector3.zero, east, axis, front),
		scale = 1,
		label = label,
		shown = false,
	}
end

-- Adds a copy for a body model (once it is dressed).
function Impostors.add(bodyModel: Model)
	if not folder then
		return
	end
	local impostor = build(bodyModel)
	if impostor then
		table.insert(impostors, impostor)
	end
end

function Impostors.init(parent: Instance)
	local created = Instance.new("Folder")
	created.Name = "SkyImpostors"
	created.Parent = parent
	folder = created
end

-- Distance from the camera where a copy sits: farther bodies a little
-- farther, so they stay behind nearer ones.
local function placement(distance: number): number
	return 2200 + 500 * math.clamp(math.log10(distance / 3000), 0, 2.6)
end

-- Every frame, after the camera moved.
function Impostors.update(cameraCFrame: CFrame, ignore: { Instance })
	local parent = folder
	if not parent then
		return
	end
	local position = cameraCFrame.Position
	local look = cameraCFrame.LookVector
	local best: Impostor? = nil
	local bestAngle = math.huge
	for _, impostor in impostors do
		local offset = impostor.center - position
		local distance = offset.Magnitude
		local show = distance > impostor.visual + SHOW_REAL
		if show ~= impostor.shown then
			impostor.shown = show
			impostor.model.Parent = if show then parent else nil
		end
		if show then
			local direction = offset / distance
			local place = placement(distance)
			local apparent = math.max(impostor.radius / distance, MIN_ANGLE)
			local scale = apparent * place / BUILD_RADIUS
			if math.abs(scale / impostor.scale - 1) > RESCALE then
				impostor.model:ScaleTo(scale)
				impostor.scale = scale
			end
			impostor.model:PivotTo(CFrame.new(position + direction * place) * impostor.rotation)
			local angle = math.acos(math.clamp(direction:Dot(look), -1, 1))
			if angle < math.max(apparent * 1.15, LABEL_ANGLE) and angle < bestAngle then
				best = impostor
				bestAngle = angle
			end
		end
	end

	-- Only name a body you can actually see (not hidden behind a planet).
	if best then
		rayParams.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(position, (best.center - position).Unit * 5000, rayParams)
		if hit then
			best = nil
		end
	end
	if best ~= labelled then
		if labelled then
			labelled.label.Enabled = false
		end
		if best then
			best.label.Enabled = true
		end
		labelled = best
	end
end

-- Longest reach of the visible copies from the camera (for the sky dome).
function Impostors.maxReach(): number
	return placement(1e9) * 1.1
end

return Impostors
