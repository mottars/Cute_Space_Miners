--!strict
-- Helpers to build cute things out of plain parts. Every part is anchored,
-- smooth and named; properties are set before parenting.

local Parts = {}

-- How many parts were made (the Earth prints it against its budget).
Parts.count = 0

-- Cylinders in Roblox run along their X axis; this turns them to run along
-- the CFrame's up (Y) axis.
Parts.UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local function setup(part: BasePart, name: string, color: Color3, material: Enum.Material?)
	part.Name = name
	part.Anchored = true
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	Parts.count += 1
end

function Parts.block(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	setup(part, name, color, material)
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

function Parts.ball(
	parent: Instance,
	name: string,
	diameter: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	setup(part, name, color, material)
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * diameter
	part.CFrame = cframe
	part.Parent = parent
	return part
end

-- A cylinder centred on `cframe`, its axis along cframe.UpVector.
function Parts.cylinder(
	parent: Instance,
	name: string,
	height: number,
	diameter: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	setup(part, name, color, material)
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(height, diameter, diameter)
	part.CFrame = cframe * Parts.UPRIGHT
	part.Parent = parent
	return part
end

-- A cylinder between two points.
function Parts.beam(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?
): Part
	local offset = to - from
	local length = math.max(offset.Magnitude, 0.05)
	local part = Instance.new("Part")
	setup(part, name, color, material)
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(length, diameter, diameter)
	-- Cylinders run along X: point X along the offset.
	local axis = offset / length
	local side = if math.abs(axis.Y) < 0.95 then Vector3.yAxis else Vector3.zAxis
	local up = axis:Cross(side).Unit
	part.CFrame = CFrame.fromMatrix((from + to) / 2, axis, up)
	part.Parent = parent
	return part
end

function Parts.wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): WedgePart
	local part = Instance.new("WedgePart")
	setup(part, name, color, material)
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

-- A squashed or stretched ball (a block drawn with the built-in sphere
-- mesh). Its collision is the box, so it is usually made soft.
function Parts.ellipsoid(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	setup(part, name, color, material)
	part.Size = size
	part.CFrame = cframe
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = parent
	return part
end

-- Small decorations: walk through them, rays and touches ignore them, no
-- shadow.
function Parts.soft<T>(part: T): T
	local basePart = part :: any
	basePart.CanCollide = false
	basePart.CanQuery = false
	basePart.CanTouch = false
	basePart.CastShadow = false
	return part
end

-- Solid but not something touch events or shadows need.
function Parts.quiet<T>(part: T): T
	local basePart = part :: any
	basePart.CanTouch = false
	basePart.CastShadow = false
	return part
end

-- An invisible marker part (for tags like VillageCenter or NpcSpawn).
function Parts.marker(parent: Instance, name: string, cframe: CFrame, size: Vector3?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size or Vector3.new(2, 0.2, 2)
	part.CFrame = cframe
	part.Parent = parent
	return part
end

function Parts.model(parent: Instance?, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	if parent then
		model.Parent = parent
	end
	return model
end

function Parts.folder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

function Parts.light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

-- Floating text above a part (always faces the camera).
function Parts.billboard(
	adornee: BasePart,
	text: string,
	height: number,
	size: number,
	maxDistance: number?
): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromScale(size, size * 0.5)
	gui.StudsOffsetWorldSpace = Vector3.zero
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = maxDistance or 120
	gui.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Parent = gui
	gui.Adornee = adornee
	gui.Parent = adornee
	return gui
end

-- Text painted on one face of a part (signs, blackboards).
function Parts.sign(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	textColor: Color3,
	font: Enum.Font?
): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = font or Enum.Font.FredokaOne
	label.TextColor3 = textColor
	label.Parent = gui
	gui.Parent = part
	return gui
end

-- Counts the parts under an instance.
function Parts.countUnder(root: Instance): number
	local total = 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			total += 1
		end
	end
	return total
end

return Parts
