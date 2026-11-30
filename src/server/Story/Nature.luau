--!strict
-- What the drilling does to nature around the robot:
--   * trees (tag Tree) fall over one by one: the model tilts to lie on the
--     ground, gets Felled = true, loses the Tree tag and becomes an OreNode
--     with Resource = "madeira" and NoRespawn = true (that is where wood
--     comes from);
--   * animals (tag Animal) get hurt (Hurt = true, Health lowered) and stay
--     hurt until a player heals them (Gameplay does that with a bandage).
-- Also tells the story when a hurt animal is healed (Nature.healed), so
-- quests can count it.
--
-- A felled tree keeps FellFrom (its standing pivot) and FelledAt (server
-- time) so clients can animate the fall.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local Ground = require(script.Parent:WaitForChild("Ground"))

local WOOD_AMOUNT = 5 -- hits of wood in a felled tree
local FALL_ANGLE = math.rad(84)
local HURT_HEALTH_FRACTION = 0.35
local HEAL_GRACE = 60 -- a healed animal is not hurt again this soon (seconds)
local MAX_BASE_DISTANCE = 40 -- a tree's base is never further than this from its pivot

local Nature = {}

-- Fires (animal, position) when a hurt animal gets healed.
Nature.healed = Signal.new() :: Signal.Signal<Instance, Vector3>

local felled: { [Instance]: CFrame } = {}
local graceUntil: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local wasHurt: { [Instance]: boolean } = {}
local watchers: { [Instance]: RBXScriptConnection } = {}
local started = false

function Nature.positionOf(instance: Instance): Vector3?
	if instance:IsA("PVInstance") then
		return instance:GetPivot().Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	end
	return nil
end

-- Tips a tree over (away from `site`) and turns it into wood to mine.
local function fell(tree: Instance, site: Vector3)
	if not tree:IsA("PVInstance") then
		return
	end
	local pivot = tree:GetPivot()
	local position = pivot.Position
	local up = Ground.up(position)
	local base = Ground.at(position - Ground.center())
	if (base - position).Magnitude > MAX_BASE_DISTANCE then
		base = position
	end
	local away = VectorMath.tangent(position - site, up)
	local axis = up:Cross(away)
	if axis.Magnitude < 1e-3 then
		axis = VectorMath.anyPerpendicular(up)
	end
	local fallen = CFrame.new(base)
		* CFrame.fromAxisAngle(axis.Unit, FALL_ANGLE)
		* CFrame.new(-base)
		* pivot

	felled[tree] = pivot
	tree.Destroying:Once(function()
		felled[tree] = nil
	end)
	tree:SetAttribute("FellFrom", pivot)
	tree:SetAttribute("FelledAt", Workspace:GetServerTimeNow())
	tree:PivotTo(fallen)
	tree:SetAttribute("Felled", true)
	tree:SetAttribute("Resource", "madeira")
	tree:SetAttribute("Amount", WOOD_AMOUNT)
	tree:SetAttribute("MaxAmount", WOOD_AMOUNT)
	-- Mined out, a fallen tree is gone for good (Gameplay reads NoRespawn).
	tree:SetAttribute("NoRespawn", true)
	CollectionService:RemoveTag(tree, Tags.Tree)
	CollectionService:AddTag(tree, Tags.OreNode)
end

-- Fells the standing tree closest to the site within `radius`. Returns
-- false when there is none left.
function Nature.fellNext(site: Vector3, radius: number): boolean
	local best: Instance? = nil
	local bestDistance = math.huge
	for _, tree in CollectionService:GetTagged(Tags.Tree) do
		if tree:GetAttribute("Felled") ~= true then
			local position = Nature.positionOf(tree)
			if position then
				local distance = (position - site).Magnitude
				if distance <= radius and distance < bestDistance then
					best = tree
					bestDistance = distance
				end
			end
		end
	end
	if best then
		fell(best, site)
		return true
	end
	return false
end

-- Fells every standing tree within `radius` at once (under the robot).
function Nature.fellWithin(site: Vector3, radius: number)
	for _, tree in CollectionService:GetTagged(Tags.Tree) do
		if tree:GetAttribute("Felled") ~= true then
			local position = Nature.positionOf(tree)
			if position and (position - site).Magnitude <= radius then
				fell(tree, site)
			end
		end
	end
end

-- Stands the felled trees back up (for /historia calma).
function Nature.restoreTrees()
	for tree, pivot in felled do
		if tree.Parent and tree:IsA("PVInstance") then
			tree:PivotTo(pivot)
			tree:SetAttribute("Felled", false)
			tree:SetAttribute("FellFrom", nil)
			tree:SetAttribute("FelledAt", nil)
			tree:SetAttribute("Resource", nil)
			tree:SetAttribute("Amount", nil)
			tree:SetAttribute("MaxAmount", nil)
			tree:SetAttribute("NoRespawn", nil)
			CollectionService:RemoveTag(tree, Tags.OreNode)
			CollectionService:AddTag(tree, Tags.Tree)
		end
	end
	table.clear(felled)
end

local function hurt(animal: Instance)
	local maxValue = animal:GetAttribute("MaxHealth")
	local healthValue = animal:GetAttribute("Health")
	local maxHealth = if typeof(maxValue) == "number" and maxValue > 0 then maxValue else 100
	local health = if typeof(healthValue) == "number" then healthValue else maxHealth
	animal:SetAttribute(
		"Health",
		math.max(1, math.min(health, math.floor(maxHealth * HURT_HEALTH_FRACTION)))
	)
	animal:SetAttribute("Hurt", true)
end

-- Hurts the animals within `radius` of the site (not the ones healed a
-- moment ago). Returns how many got hurt.
function Nature.hurtAnimals(site: Vector3, radius: number): number
	local now = os.clock()
	local count = 0
	for _, animal in CollectionService:GetTagged(Tags.Animal) do
		if animal:GetAttribute("Hurt") ~= true and (graceUntil[animal] or 0) <= now then
			local position = Nature.positionOf(animal)
			if position and (position - site).Magnitude <= radius then
				hurt(animal)
				count += 1
			end
		end
	end
	return count
end

local function watchAnimal(animal: Instance)
	if watchers[animal] then
		return
	end
	wasHurt[animal] = animal:GetAttribute("Hurt") == true
	watchers[animal] = animal:GetAttributeChangedSignal("Hurt"):Connect(function()
		local isHurt = animal:GetAttribute("Hurt") == true
		local before = wasHurt[animal]
		wasHurt[animal] = isHurt
		if before and not isHurt then
			graceUntil[animal] = os.clock() + HEAL_GRACE
			local position = Nature.positionOf(animal)
			if position then
				Nature.healed:Fire(animal, position)
			end
		end
	end)
end

local function unwatchAnimal(animal: Instance)
	local connection = watchers[animal]
	if connection then
		connection:Disconnect()
	end
	watchers[animal] = nil
	wasHurt[animal] = nil
end

-- Starts watching animals for heals. Safe to call more than once.
function Nature.start()
	if started then
		return
	end
	started = true
	for _, animal in CollectionService:GetTagged(Tags.Animal) do
		watchAnimal(animal)
	end
	CollectionService:GetInstanceAddedSignal(Tags.Animal):Connect(watchAnimal)
	CollectionService:GetInstanceRemovedSignal(Tags.Animal):Connect(unwatchAnimal)
end

return Nature
