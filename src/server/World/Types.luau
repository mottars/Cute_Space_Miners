--!strict
-- Types shared by the world builders (World/Earth, World/Bodies).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))

-- Everything a builder needs to dress one celestial body.
export type BodyContext = {
	id: string, -- body id from Data/bodies.json, e.g. "moon"
	data: GameData.Body,
	-- Workspace.SolarSystem.<id>. Put walkable ground parts in model.Ground
	-- and everything else in model.Decorations (both folders exist).
	model: Model,
	center: Vector3, -- world position of the body's centre
	radius: number, -- studs (mean surface; sea level on the Earth)
	gravityPart: BasePart, -- the invisible GravityBody part at the centre
	sunPosition: Vector3,
}

return nil
