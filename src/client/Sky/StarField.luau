--!strict
-- The night of space: an inside-out dome around the camera (dark in space,
-- see-through in the Earth's daytime, tinted on worlds with air) and
-- twinkling stars with a Milky Way band and faint nebulae. Client only.

local Workspace = game:GetService("Workspace")

local StarField = {}

local STAR_DISTANCE = 4900
local MIN_DOME = 5200
local STARS = 320
local MILKY_WAY = 140
local TWINKLE_PER_FRAME = 24
local MOVE_THRESHOLD = 4 -- studs the camera moves before the stars follow
local MESH_PART = 2048

type Star = { part: Part, offset: Vector3, base: number, phase: number, speed: number }

local stars: { Star } = {}
local parts: { BasePart } = {}
local offsets: { Vector3 } = {}
local cframes: { CFrame } = {}
local dome: Part? = nil
local domeMesh: SpecialMesh? = nil
local domeRadius = 0
local anchorPosition: Vector3? = nil
local twinkleIndex = 1
local rng = Random.new(20260)

local function makePart(parent: Instance, size: number, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local STAR_COLORS = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(200, 220, 255),
	Color3.fromRGB(255, 240, 200),
	Color3.fromRGB(255, 210, 230),
}

local function addStar(parent: Instance, direction: Vector3, size: number, base: number)
	local color = STAR_COLORS[rng:NextInteger(1, #STAR_COLORS)]
	local part = makePart(parent, size, color, base)
	local offset = direction * STAR_DISTANCE
	table.insert(stars, {
		part = part,
		offset = offset,
		base = base,
		phase = rng:NextNumber(0, 2 * math.pi),
		speed = rng:NextNumber(0.6, 2.2),
	})
	table.insert(parts, part)
	table.insert(offsets, offset)
	table.insert(cframes, CFrame.new())
end

function StarField.init(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "SkyStars"
	folder.Parent = parent

	local domePart = makePart(folder, MESH_PART, Color3.fromRGB(4, 4, 14), 1)
	domePart.Name = "SpaceDome"
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = domePart
	dome = domePart
	domeMesh = mesh

	for _ = 1, STARS do
		local size = if rng:NextNumber() < 0.08
			then rng:NextNumber(14, 20)
			else rng:NextNumber(6, 11)
		addStar(folder, rng:NextUnitVector(), size, rng:NextNumber(0, 0.35))
	end
	-- The Milky Way: many faint stars along a tilted band.
	local bandNormal = Vector3.new(0.3, 1, 0.5).Unit
	for _ = 1, MILKY_WAY do
		local direction = rng:NextUnitVector()
		direction = (direction - bandNormal * direction:Dot(bandNormal) * rng:NextNumber(0.85, 1)).Unit
		addStar(folder, direction, rng:NextNumber(4, 8), rng:NextNumber(0.35, 0.6))
	end
	-- Faint nebulae.
	for index, color in
		{ Color3.fromRGB(150, 80, 220), Color3.fromRGB(70, 120, 230), Color3.fromRGB(220, 90, 160) }
	do
		local direction = (rng:NextUnitVector() + bandNormal * (index - 2) * 0.3).Unit
		local nebula = makePart(folder, rng:NextNumber(700, 1100), color, 0.93)
		table.insert(
			stars,
			{ part = nebula, offset = direction * STAR_DISTANCE, base = 0.93, phase = 0, speed = 0 }
		)
		table.insert(parts, nebula)
		table.insert(offsets, direction * STAR_DISTANCE)
		table.insert(cframes, CFrame.new())
	end
end

-- space: 0 on the Earth in daylight, 1 out in space or at night.
-- tint/tintAmount: the colour of the air of the world you are on.
function StarField.update(
	cameraPosition: Vector3,
	space: number,
	reach: number,
	tint: Color3,
	tintAmount: number
)
	local domePart = dome
	local mesh = domeMesh
	if not domePart or not mesh then
		return
	end

	-- The dome sits behind every copy and every real body you can see.
	local radius = math.max(MIN_DOME, reach + 200)
	if math.abs(radius - domeRadius) > 1 then
		domeRadius = radius
		-- A negative scale turns the sphere inside out, so it is seen from inside.
		mesh.Scale = Vector3.one * -(radius * 2 / MESH_PART)
	end
	domePart.CFrame = CFrame.new(cameraPosition)
	domePart.Color = Color3.fromRGB(4, 4, 14):Lerp(tint, tintAmount)
	domePart.Transparency = 1 - math.max(space, tintAmount * 0.85)

	local anchor = anchorPosition
	if not anchor or (cameraPosition - anchor).Magnitude > MOVE_THRESHOLD then
		anchorPosition = cameraPosition
		for index, offset in offsets do
			cframes[index] = CFrame.new(cameraPosition + offset)
		end
		Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	-- Twinkle a few stars each frame; fade them in daylight.
	local now = os.clock()
	local hide = 1 - space
	for _ = 1, TWINKLE_PER_FRAME do
		local star = stars[twinkleIndex]
		twinkleIndex = twinkleIndex % #stars + 1
		local flicker = if star.speed > 0
			then 0.18 * (0.5 + 0.5 * math.sin(now * star.speed + star.phase))
			else 0
		star.part.Transparency = math.min(1, star.base + flicker + hide * (1 - star.base) * 0.9)
	end
end

return StarField
