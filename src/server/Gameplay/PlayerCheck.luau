--!strict
-- Small server-side checks shared by the gameplay systems: is the player's
-- character alive, how far is something from it (as the server sees it),
-- and is a value sent by a client sane.
--
-- SECURITY: every remote handler in the gameplay systems goes through these
-- before trusting anything a client sent.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local PlayerCheck = {}

-- The HumanoidRootPart of a living character, or nil.
function PlayerCheck.getRoot(player: Player): BasePart?
	local character = player.Character
	if not character or character.Parent == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function PlayerCheck.getHumanoid(player: Player): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

-- A real number (not NaN, not infinite).
function PlayerCheck.isFinite(value: unknown): boolean
	return typeof(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function PlayerCheck.isFiniteVector(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local vector = value :: Vector3
	return PlayerCheck.isFinite(vector.X)
		and PlayerCheck.isFinite(vector.Y)
		and PlayerCheck.isFinite(vector.Z)
end

-- A whole number between min and max (inclusive).
function PlayerCheck.isInteger(value: unknown, min: number, max: number): boolean
	if not PlayerCheck.isFinite(value) then
		return false
	end
	local number = value :: number
	return number == math.floor(number) and number >= min and number <= max
end

-- A short id string, as the data files use ("picareta_pedra").
function PlayerCheck.isId(value: unknown): boolean
	return typeof(value) == "string" and #value > 0 and #value <= 64
end

-- Distance from a point to the surface of a part's box (0 when inside).
local function distanceToBox(point: Vector3, cframe: CFrame, size: Vector3): number
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size / 2
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - clamped).Magnitude
end

-- Distance from a point to a part or model (to its bounding box, so big
-- rocks can be reached from their side, not only from their centre).
function PlayerCheck.distanceTo(point: Vector3, target: Instance): number
	if target:IsA("BasePart") then
		return distanceToBox(point, target.CFrame, target.Size)
	elseif target:IsA("Model") then
		local cframe, size = target:GetBoundingBox()
		return distanceToBox(point, cframe, size)
	elseif target:IsA("Attachment") then
		return (target.WorldPosition - point).Magnitude
	end
	return math.huge
end

-- The centre of a part or model.
function PlayerCheck.positionOf(target: Instance): Vector3?
	if target:IsA("BasePart") then
		return target.Position
	elseif target:IsA("Model") then
		return target:GetPivot().Position
	elseif target:IsA("Attachment") then
		return target.WorldPosition
	end
	return nil
end

-- The instance itself or its closest ancestor with a tag (a client may send
-- a part inside a tagged model). Only things in the Workspace count.
function PlayerCheck.findTagged(instance: Instance, tag: string): Instance?
	if not instance:IsDescendantOf(Workspace) then
		return nil
	end
	local current: Instance? = instance
	local depth = 0
	while current and current ~= Workspace and depth < 6 do
		if CollectionService:HasTag(current, tag) then
			return current
		end
		current = current.Parent
		depth += 1
	end
	return nil
end

-- True when a point is within `radius` studs of any instance with `tag`
-- (used to keep the village safe from digging).
function PlayerCheck.isNearTagged(point: Vector3, tag: string, radius: number): boolean
	for _, instance in CollectionService:GetTagged(tag) do
		local position = PlayerCheck.positionOf(instance)
		if position and (position - point).Magnitude < radius then
			return true
		end
	end
	return false
end

-- A random number of seconds between min and max.
function PlayerCheck.randomDelay(min: number, max: number): number
	return min + math.random() * (max - min)
end

return PlayerCheck
