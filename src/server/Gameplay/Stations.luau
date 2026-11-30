--!strict
-- Finds crafting stations (tag Station, attribute StationId) near a point.
-- Any player's station counts: friends can share a laboratory.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local PlayerCheck = require(script.Parent:WaitForChild("PlayerCheck"))

local Stations = {}

-- How close you must stand to a station to use it.
Stations.RANGE = 12

-- The nearest station of this kind within `range` studs of `position`.
function Stations.findNear(stationId: string, position: Vector3, range: number?): Instance?
	local limit = range or Stations.RANGE
	local best: Instance? = nil
	local bestDistance = limit
	for _, station in CollectionService:GetTagged(Tags.Station) do
		if station:GetAttribute("StationId") == stationId and station:IsDescendantOf(Workspace) then
			local distance = PlayerCheck.distanceTo(position, station)
			if distance <= bestDistance then
				best = station
				bestDistance = distance
			end
		end
	end
	return best
end

return Stations
