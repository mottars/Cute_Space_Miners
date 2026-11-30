--!strict
--!native
-- Writes the Earth into Roblox smooth Terrain.
--
-- The deep inside is filled at once with two balls (rock, and the glowing
-- core for the "dig to the core" mission). Only the shell where the surface
-- can be (from below the deepest seabed to above the highest peak) is
-- written voxel by voxel, in 64-stud chunks, from the Heightmap grid:
--   * solid occupancy comes from the distance to the surface, so slopes
--     are smooth;
--   * water fills the sea up to sea level, and rivers and the lake up to
--     their own level;
--   * the village's plaza and paths are paved (VillagePlan).
-- Water and ground can share a voxel (smooth shores) through
-- WriteVoxelChannels; if that is not available, WriteVoxels is used.

local Workspace = game:GetService("Workspace")

local Heightmap = require(script.Parent:WaitForChild("Heightmap"))
local Layout = require(script.Parent:WaitForChild("Layout"))
local Palette = require(script.Parent:WaitForChild("Palette"))
local VillagePlan = require(script.Parent:WaitForChild("VillagePlan"))

local TerrainWriter = {}

local VOXEL = 4
local CHUNK_VOXELS = 16
local CHUNK = VOXEL * CHUNK_VOXELS

-- Surface material for the top voxels, a few studs down, and deep down.
local SURFACE_DEPTH = 4.5
local UNDER_DEPTH = 10

-- Directions closer to the village than this (cosine of the angle) are
-- checked for paving.
local VILLAGE_COS = math.cos(180 / VillagePlan.SURFACE_RADIUS)

local AIR = Enum.Material.Air
local ROCK = Enum.Material.Rock
local CORE = Enum.Material.CrackedLava
local WATER = Enum.Material.Water

-- Colours, water and grass.
function TerrainWriter.applyLook()
	local terrain = Workspace.Terrain
	for _, entry in Palette.TERRAIN do
		terrain:SetMaterialColor(entry.material, entry.color)
	end
	terrain.WaterColor = Palette.WATER_COLOR
	terrain.WaterTransparency = 0.3
	terrain.WaterReflectance = 0.35
	terrain.WaterWaveSize = 0.1
	terrain.WaterWaveSpeed = 8
	-- Animated grass on the Grass material.
	local ok = pcall(function()
		terrain.Decoration = true
		terrain.GrassLength = 0.7
	end)
	if not ok then
		warn("[Earth] could not turn on animated grass")
	end
end

local function create3d(fill: any): { { { any } } }
	local array = table.create(CHUNK_VOXELS)
	for x = 1, CHUNK_VOXELS do
		local plane = table.create(CHUNK_VOXELS)
		for y = 1, CHUNK_VOXELS do
			plane[y] = table.create(CHUNK_VOXELS, fill)
		end
		array[x] = plane
	end
	return array
end

-- Distance from `point` to the nearest and farthest points of a box.
local function boxDistances(point: Vector3, low: Vector3, high: Vector3): (number, number)
	local function axis(p: number, a: number, b: number): (number, number)
		local near = if p < a then a - p elseif p > b then p - b else 0
		local far = math.max(math.abs(p - a), math.abs(p - b))
		return near, far
	end
	local nx, fx = axis(point.X, low.X, high.X)
	local ny, fy = axis(point.Y, low.Y, high.Y)
	local nz, fz = axis(point.Z, low.Z, high.Z)
	return math.sqrt(nx * nx + ny * ny + nz * nz), math.sqrt(fx * fx + fy * fy + fz * fz)
end

export type Stats = {
	chunks: number,
	mode: string,
	seconds: number,
}

-- Writes the whole Earth. `step` is called after every chunk (the caller
-- yields there now and then so the server keeps running).
function TerrainWriter.write(center: Vector3, step: () -> ()): Stats
	local startedAt = os.clock()
	local terrain = Workspace.Terrain
	local heights, waterLevels, materialIds = Heightmap.grid()

	local N = Heightmap.N
	local NN = N * N
	local HALF_SPAN = (N - 1) / 2
	local R = Layout.SEA_RADIUS

	local materials: { Enum.Material } = {}
	local under: { number } = {}
	local deep: { number } = {}
	for id, entry in Palette.TERRAIN do
		materials[id] = entry.material
		under[id] = entry.under
		deep[id] = Palette.TERRAIN[entry.under].under
	end

	local innerRadius = R + Heightmap.minHeight - 10
	local outerRadius = R + Heightmap.maxHeight + 6
	local coreRadius = R * Layout.CORE_FRACTION
	local inner2 = innerRadius * innerRadius
	local outer2 = outerRadius * outerRadius
	local core2 = coreRadius * coreRadius

	terrain:FillBall(center, innerRadius, ROCK)
	terrain:FillBall(center, coreRadius, CORE)
	step()

	local solidMaterial = create3d(AIR)
	local solidOccupancy = create3d(0)
	local liquidOccupancy = create3d(0)
	local plainMaterial: { { { any } } }? = nil
	local plainOccupancy: { { { any } } }? = nil

	local extent = outerRadius + VOXEL
	local lowX = math.floor((center.X - extent) / CHUNK) * CHUNK
	local lowY = math.floor((center.Y - extent) / CHUNK) * CHUNK
	local lowZ = math.floor((center.Z - extent) / CHUNK) * CHUNK
	local countX = math.ceil((center.X + extent - lowX) / CHUNK)
	local countY = math.ceil((center.Y + extent - lowY) / CHUNK)
	local countZ = math.ceil((center.Z + extent - lowZ) / CHUNK)

	-- Fills the three channel arrays for one chunk. Returns the world
	-- position of a voxel that is only water, if there is one.
	local function fillChunk(baseX: number, baseY: number, baseZ: number): Vector3?
		local waterProbe: Vector3? = nil
		for ix = 1, CHUNK_VOXELS do
			local x = baseX + (ix - 0.5) * VOXEL - center.X
			local materialX = solidMaterial[ix]
			local solidX = solidOccupancy[ix]
			local liquidX = liquidOccupancy[ix]
			for iy = 1, CHUNK_VOXELS do
				local y = baseY + (iy - 0.5) * VOXEL - center.Y
				local xy2 = x * x + y * y
				local materialXY = materialX[iy]
				local solidXY = solidX[iy]
				local liquidXY = liquidX[iy]
				for iz = 1, CHUNK_VOXELS do
					local z = baseZ + (iz - 0.5) * VOXEL - center.Z
					local r2 = xy2 + z * z
					local material = AIR
					local solid = 0
					local liquid = 0
					if r2 <= inner2 then
						material = if r2 <= core2 then CORE else ROCK
						solid = 1
					elseif r2 < outer2 then
						local r = math.sqrt(r2)
						local inverse = 1 / r
						local ux, uy, uz = x * inverse, y * inverse, z * inverse

						-- Cube face and position on it (as Heightmap's faceUV).
						local ax, ay, az = math.abs(ux), math.abs(uy), math.abs(uz)
						local face: number, u: number, v: number
						if ax >= ay and ax >= az then
							face = if ux > 0 then 0 else 1
							u = uy / ax
							v = uz / ax
						elseif ay >= az then
							face = if uy > 0 then 2 else 3
							u = ux / ay
							v = uz / ay
						else
							face = if uz > 0 then 4 else 5
							u = ux / az
							v = uy / az
						end
						local fi = (u + 1) * HALF_SPAN
						local fj = (v + 1) * HALF_SPAN
						local i0 = math.floor(fi)
						local j0 = math.floor(fj)
						if i0 > N - 2 then
							i0 = N - 2
						elseif i0 < 0 then
							i0 = 0
						end
						if j0 > N - 2 then
							j0 = N - 2
						elseif j0 < 0 then
							j0 = 0
						end
						local ti = fi - i0
						local tj = fj - j0
						local base = face * NN + j0 * N + i0 + 1
						local h00 = heights[base]
						local h10 = heights[base + 1]
						local h01 = heights[base + N]
						local h11 = heights[base + N + 1]
						local low = h00 + (h10 - h00) * ti
						local h = low + (h01 + (h11 - h01) * ti - low) * tj
						local nearest = base
							+ (if ti >= 0.5 then 1 else 0)
							+ (if tj >= 0.5 then N else 0)
						local level = waterLevels[nearest]

						local d = R + h - r
						solid = d * 0.25 + 0.5
						if solid > 0 then
							if solid > 1 then
								solid = 1
							end
							local id = materialIds[nearest]
							if d < SURFACE_DEPTH then
								if uy > VILLAGE_COS and h > level + 0.2 then
									local paved = VillagePlan.materialAt(Vector3.new(ux, uy, uz))
									if paved then
										id = paved
									end
								end
							elseif d < UNDER_DEPTH then
								id = under[id]
							else
								id = deep[id]
							end
							material = materials[id]
						else
							solid = 0
						end

						if solid < 1 then
							liquid = (R + level - r) * 0.25 + 0.5
							if liquid <= 0 then
								liquid = 0
							elseif liquid >= 1 then
								liquid = 1
								if solid == 0 and not waterProbe then
									waterProbe = Vector3.new(
										baseX + (ix - 0.5) * VOXEL,
										baseY + (iy - 0.5) * VOXEL,
										baseZ + (iz - 0.5) * VOXEL
									)
								end
							end
						end
					end
					materialXY[iz] = material
					solidXY[iz] = solid
					liquidXY[iz] = liquid
				end
			end
		end
		return waterProbe
	end

	-- Old-style voxels hold one material each: water wins where the ground
	-- fills less than half of a voxel.
	local function writePlain(region: Region3)
		local materialArray = plainMaterial or create3d(AIR)
		local occupancyArray = plainOccupancy or create3d(0)
		plainMaterial = materialArray
		plainOccupancy = occupancyArray
		for ix = 1, CHUNK_VOXELS do
			for iy = 1, CHUNK_VOXELS do
				local materialRow = materialArray[ix][iy]
				local occupancyRow = occupancyArray[ix][iy]
				local solidRow = solidOccupancy[ix][iy]
				local liquidRow = liquidOccupancy[ix][iy]
				local groundRow = solidMaterial[ix][iy]
				for iz = 1, CHUNK_VOXELS do
					local solid: number = solidRow[iz]
					local liquid: number = liquidRow[iz]
					if solid >= 0.5 or (solid > 0 and liquid < 0.5) then
						materialRow[iz] = groundRow[iz]
						occupancyRow[iz] = if liquid >= 0.5 then 1 else solid
					elseif liquid > 0 then
						materialRow[iz] = WATER
						occupancyRow[iz] = if solid > 0 then 1 else liquid
					else
						materialRow[iz] = AIR
						occupancyRow[iz] = 0
					end
				end
			end
		end
		terrain:WriteVoxels(region, VOXEL, materialArray, occupancyArray)
	end

	-- Writes every chunk of the shell. Returns false when the channel
	-- writer turned out not to work (then everything is written again).
	local function writeAll(useChannels: boolean): (boolean, number)
		local verified = not useChannels
		local written = 0
		for cx = 0, countX - 1 do
			for cy = 0, countY - 1 do
				for cz = 0, countZ - 1 do
					local low = Vector3.new(lowX + cx * CHUNK, lowY + cy * CHUNK, lowZ + cz * CHUNK)
					local high = low + Vector3.one * CHUNK
					local nearDistance, farDistance = boxDistances(center, low, high)
					if farDistance >= innerRadius - VOXEL and nearDistance <= outerRadius then
						local probe = fillChunk(low.X, low.Y, low.Z)
						local region = Region3.new(low, high)
						if useChannels then
							local ok, problem = pcall(function()
								terrain:WriteVoxelChannels(region, VOXEL, {
									SolidMaterial = solidMaterial,
									SolidOccupancy = solidOccupancy,
									LiquidOccupancy = liquidOccupancy,
								})
							end)
							if not ok then
								warn(
									`[Earth] WriteVoxelChannels failed ({problem}); using WriteVoxels`
								)
								return false, written
							end
							if not verified and probe then
								verified = true
								local corner = probe - Vector3.one * (VOXEL / 2)
								local readMaterials = terrain:ReadVoxels(
									Region3.new(corner, corner + Vector3.one * VOXEL),
									VOXEL
								)
								if readMaterials[1][1][1] ~= WATER then
									warn("[Earth] terrain water did not stick; using WriteVoxels")
									return false, written
								end
							end
						else
							writePlain(region)
						end
						written += 1
						step()
					end
				end
			end
		end
		return true, written
	end

	local mode = "channels"
	local ok, chunks = writeAll(true)
	if not ok then
		mode = "voxels"
		local _, plainChunks = writeAll(false)
		chunks = plainChunks
	end
	return {
		chunks = chunks,
		mode = mode,
		seconds = os.clock() - startedAt,
	}
end

return TerrainWriter
