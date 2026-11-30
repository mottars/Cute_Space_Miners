--!strict
-- Finding spots on the Earth's real ground for decorations, ores, pickups
-- and animals: raycasts toward the centre, biome and water checks, spacing
-- so things do not overlap, and keep-out areas (village buildings, paths).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Surface =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("Surface"))

local Geo = require(script.Parent:WaitForChild("Geo"))
local Heightmap = require(script.Parent:WaitForChild("Heightmap"))
local Layout = require(script.Parent:WaitForChild("Layout"))
local Palette = require(script.Parent:WaitForChild("Palette"))
local VillagePlan = require(script.Parent:WaitForChild("VillagePlan"))

local Placement = {}

local R = Layout.SEA_RADIUS
local center = Vector3.zero
local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.IgnoreWater = true

function Placement.init(earthCenter: Vector3)
	center = earthCenter
	terrainParams.FilterDescendantsInstances = { Workspace.Terrain }
end

function Placement.center(): Vector3
	return center
end

export type Ground = {
	position: Vector3, -- on the solid ground (under water, if any)
	normal: Vector3, -- surface normal
	up: Vector3, -- away from the Earth's centre
	direction: Vector3, -- unit, from the centre
	material: Enum.Material,
	height: number, -- above sea level
	waterDepth: number, -- 0 on dry land
	biome: string,
}

-- The solid ground in a direction from the Earth's centre.
function Placement.ground(direction: Vector3): Ground
	local up = direction.Unit
	local top = R + Heightmap.maxHeight + 20
	local bottom = R + Heightmap.minHeight - 20
	local hit = Workspace:Raycast(center + up * top, -up * (top - bottom), terrainParams)
	local position: Vector3
	local normal: Vector3
	local material: Enum.Material
	if hit then
		position = hit.Position
		normal = hit.Normal
		material = hit.Material
	else
		-- The terrain is not there (yet): trust the heightmap.
		position = center + up * (R + Heightmap.heightAt(up))
		normal = up
		material = Palette.TERRAIN[Heightmap.materialIdAt(up)].material
	end
	local height = (position - center).Magnitude - R
	local waterDepth = math.max(Heightmap.waterLevelAt(up) - height, 0)
	return {
		position = position,
		normal = normal,
		up = up,
		direction = up,
		material = material,
		height = height,
		waterDepth = if waterDepth > 0.15 then waterDepth else 0,
		biome = Heightmap.biomeAt(up),
	}
end

-- A CFrame standing on the ground: "up" blends from away-from-centre
-- (0) to the surface normal (1); the base sinks `sink` studs into the
-- ground so nothing floats.
function Placement.standing(ground: Ground, spin: number, normalBlend: number, sink: number): CFrame
	local up = ground.up
	if normalBlend > 0 and ground.normal:Dot(up) > 0.2 then
		up = (up * (1 - normalBlend) + ground.normal * normalBlend).Unit
	end
	return Surface.standingCFrame(ground.position - up * sink, up, spin)
end

-- Spacing ----------------------------------------------------------------

local CELL = 8
type Entry = { position: Vector3, radius: number }
local buckets: { [number]: { Entry } } = {}

local function key(ix: number, iy: number, iz: number): number
	return (ix + 512) * 1048576 + (iy + 512) * 1024 + (iz + 512)
end

-- True when a circle of `radius` at `position` overlaps nothing reserved.
function Placement.isClear(position: Vector3, radius: number): boolean
	local ix = math.floor(position.X / CELL)
	local iy = math.floor(position.Y / CELL)
	local iz = math.floor(position.Z / CELL)
	local reach = math.max(1, math.ceil((radius + 6) / CELL))
	for dx = -reach, reach do
		for dy = -reach, reach do
			for dz = -reach, reach do
				local bucket = buckets[key(ix + dx, iy + dy, iz + dz)]
				if bucket then
					for _, entry in bucket do
						if (entry.position - position).Magnitude < radius + entry.radius then
							return false
						end
					end
				end
			end
		end
	end
	return true
end

function Placement.reserve(position: Vector3, radius: number)
	local k = key(
		math.floor(position.X / CELL),
		math.floor(position.Y / CELL),
		math.floor(position.Z / CELL)
	)
	local bucket = buckets[k]
	if not bucket then
		bucket = {}
		buckets[k] = bucket
	end
	table.insert(bucket, { position = position, radius = radius })
end

-- Keep-out areas (directions + radius in studs of arc).
type KeepOut = { direction: Vector3, cosine: number }
local keepOuts: { KeepOut } = {}

function Placement.keepOut(direction: Vector3, radius: number)
	table.insert(keepOuts, { direction = direction.Unit, cosine = math.cos(radius / R) })
end

-- False inside the village's buildings, plaza, paths and keep-out areas
-- (with `margin` studs to spare).
function Placement.isFree(direction: Vector3, margin: number): boolean
	local unit = direction.Unit
	for _, area in keepOuts do
		if unit:Dot(area.direction) > area.cosine then
			return false
		end
	end
	if unit.Y > 0.6 then
		local p = VillagePlan.toPlan(unit)
		if p.Magnitude < VillagePlan.PLAZA_RADIUS + margin then
			return false
		end
		for _, zone in VillagePlan.PAVED do
			if (p - zone.at).Magnitude < zone.radius + margin then
				return false
			end
		end
		if VillagePlan.pathClearance(p) < margin then
			return false
		end
	end
	return true
end

-- Scattering ----------------------------------------------------------------

export type Spec = {
	count: number,
	biomes: { [string]: boolean }?, -- allowed biomes (nil = any)
	around: Vector3?, -- only within `radius` of this direction
	radius: number?, -- studs of arc
	minRadius: number?, -- and at least this far from `around`
	wet: boolean?, -- true: only under water; false or nil: only dry land
	minDepth: number?, -- under water: depth range
	maxDepth: number?,
	maxSlope: number?, -- largest allowed angle from "up", degrees
	spacing: number, -- radius kept free around each
	margin: number?, -- distance from village paths and buildings
	minHeight: number?,
	maxHeight: number?,
	materials: { [Enum.Material]: boolean }?, -- allowed ground materials
	accept: ((Ground) -> boolean)?,
	tries: number?, -- attempts per item
}

-- Finds one spot that matches a spec (nil when none was found).
function Placement.find(rng: Random, spec: Spec): Ground?
	local tries = spec.tries or 40
	local maxSlopeCos = math.cos(math.rad(spec.maxSlope or 40))
	local around = spec.around
	local radius = (spec.radius or 1e6) / R
	local minRadiusCos = if spec.minRadius then math.cos(spec.minRadius / R) else 2
	for _ = 1, tries do
		local direction = if around
			then Geo.randomInCap(rng, around, math.min(radius, math.pi))
			else Geo.randomDirection(rng)
		if around and direction:Dot(around) > minRadiusCos then
			continue
		end
		local biomes = spec.biomes
		if biomes and not biomes[Heightmap.biomeAt(direction)] then
			continue
		end
		-- Cheap water check before the raycast.
		local wetHere = Heightmap.isWet(direction)
		if (spec.wet == true) ~= wetHere then
			continue
		end
		if not Placement.isFree(direction, spec.margin or 2) then
			continue
		end
		local ground = Placement.ground(direction)
		local isWet = ground.waterDepth > 0
		if (spec.wet == true) ~= isWet then
			continue
		end
		if spec.wet then
			if spec.minDepth and ground.waterDepth < spec.minDepth then
				continue
			end
			if spec.maxDepth and ground.waterDepth > spec.maxDepth then
				continue
			end
		end
		if spec.minHeight and ground.height < spec.minHeight then
			continue
		end
		if spec.maxHeight and ground.height > spec.maxHeight then
			continue
		end
		if ground.normal:Dot(ground.up) < maxSlopeCos then
			continue
		end
		local materials = spec.materials
		if materials and not materials[ground.material] then
			continue
		end
		if not Placement.isClear(ground.position, spec.spacing) then
			continue
		end
		local accept = spec.accept
		if accept and not accept(ground) then
			continue
		end
		return ground
	end
	return nil
end

-- Places `spec.count` things. `build` makes one at a spot; spots are
-- reserved so later things keep their distance. Returns how many were
-- placed.
function Placement.scatter(rng: Random, spec: Spec, build: (Ground, Random) -> ()): number
	local placed = 0
	for _ = 1, spec.count do
		local ground = Placement.find(rng, spec)
		if ground then
			Placement.reserve(ground.position, spec.spacing)
			build(ground, rng)
			placed += 1
		end
	end
	return placed
end

-- Ground at a point given in village plan coordinates.
function Placement.villageGround(at: Vector2): Ground
	return Placement.ground(VillagePlan.directionOf(at))
end

-- A spot on a ring around a direction (for groves, herds, clusters).
function Placement.near(
	rng: Random,
	direction: Vector3,
	minStuds: number,
	maxStuds: number
): Vector3
	local unit = direction.Unit
	local side = if math.abs(unit.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	local tangent = unit:Cross(side).Unit
	local around = CFrame.fromAxisAngle(unit, rng:NextNumber(0, 2 * math.pi))
		:VectorToWorldSpace(tangent)
	local angle = rng:NextNumber(minStuds, maxStuds) / R
	return CFrame.fromAxisAngle(around, angle):VectorToWorldSpace(unit)
end

-- Moves a direction `studs` along the ground toward `heading` (a tangent).
function Placement.offset(direction: Vector3, heading: Vector3, studs: number): Vector3
	local unit = direction.Unit
	local tangent = heading - unit * heading:Dot(unit)
	if tangent.Magnitude < 1e-6 then
		return unit
	end
	local axis = unit:Cross(tangent.Unit)
	return CFrame.fromAxisAngle(axis, studs / R):VectorToWorldSpace(unit)
end

return Placement
