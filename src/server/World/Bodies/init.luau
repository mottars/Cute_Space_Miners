--!strict
-- Builds every celestial body except the Earth: the Sun, planets, moons, the
-- comet and the mothership. PLACEHOLDER: plain coloured balls, until the
-- Solar System team replaces them (see docs/ARCHITECTURE.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))
local Types = require(script.Parent.Parent:WaitForChild("Types"))

local Bodies = {}

-- Parts cannot be bigger than this on any axis; bigger bodies are drawn
-- with a scaled mesh.
local MAX_PART_SIZE = 2048

local function buildBall(context: Types.BodyContext)
	local diameter = context.radius * 2
	local part = Instance.new("Part")
	part.Name = "Surface"
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.Color = GameData.bodyColor(context.id)
	part.Material = if context.data.type == "estrela"
		then Enum.Material.Neon
		else Enum.Material.SmoothPlastic
	part.CanCollide = context.data.walkable
	part.CastShadow = context.data.type ~= "estrela"
	if diameter > MAX_PART_SIZE then
		part.Size = Vector3.one * MAX_PART_SIZE
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.one * (diameter / MAX_PART_SIZE)
		mesh.Parent = part
	else
		part.Size = Vector3.one * diameter
	end
	part.Position = context.center
	part.Parent = if context.data.walkable
		then context.model:FindFirstChild("Ground")
		else context.model:FindFirstChild("Decorations")
end

function Bodies.buildAll(contexts: { Types.BodyContext })
	for _, context in contexts do
		buildBall(context)
	end
end

return Bodies
