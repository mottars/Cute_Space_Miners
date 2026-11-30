--!strict
-- Publishes a small picture of the Earth for the client's map (key M):
-- a grid of biomes in latitude/longitude, plus the named places. Built once
-- the world is ready, into ReplicatedStorage.EarthMap (a StringValue: one
-- character per cell, "a" = Heightmap.BIOMES[1]...; attributes Width,
-- Height, Biomes and Places, the last two as JSON).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))

local EarthFolder = script.Parent.Parent:WaitForChild("World"):WaitForChild("Earth")
local Heightmap = require(EarthFolder:WaitForChild("Heightmap"))
local Layout = require(EarthFolder:WaitForChild("Layout"))

local World = require(script.Parent:WaitForChild("World"))

local MapSystem = {}

local WIDTH = 72 -- 5 degrees of longitude per cell
local HEIGHT = 36 -- 5 degrees of latitude per cell

-- Names shown on the map for Layout.PLACES.
local PLACE_NAMES: { [string]: string } = {
	vila = "Vila",
	vale = "Vale",
	lago = "Lago",
	rio = "Rio",
	praia = "Praia",
	montanha = "Montanhas",
	deserto = "Deserto",
	salina = "Salina",
	vulcao = "Vulcão",
	falesias = "Falésias",
	polo_norte = "Polo Norte",
	polo_sul = "Polo Sul",
	floresta = "Floresta",
}

function MapSystem.start()
	World.waitUntilReady()
	local letters = table.create(WIDTH * HEIGHT)
	for row = 0, HEIGHT - 1 do
		local latitude = 90 - (row + 0.5) * (180 / HEIGHT)
		for column = 0, WIDTH - 1 do
			local longitude = -180 + (column + 0.5) * (360 / WIDTH)
			local biome = World.biomeAt(Surface.directionFromLatLon(latitude, longitude))
			local id = Heightmap.BIOME_IDS[biome] or 1
			table.insert(letters, string.char(96 + id))
		end
		if row % 6 == 5 then
			task.wait()
		end
	end

	local places = {}
	for id, direction in Layout.PLACES do
		local latitude, longitude = Surface.latLonFromDirection(direction)
		table.insert(places, { name = PLACE_NAMES[id] or id, lat = latitude, lon = longitude })
	end

	local value = Instance.new("StringValue")
	value.Name = "EarthMap"
	value.Value = table.concat(letters)
	value:SetAttribute("Width", WIDTH)
	value:SetAttribute("Height", HEIGHT)
	value:SetAttribute("Biomes", HttpService:JSONEncode(Heightmap.BIOMES))
	value:SetAttribute("Places", HttpService:JSONEncode(places))
	value.Parent = ReplicatedStorage
end

return MapSystem
