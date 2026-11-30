--!strict
-- Workspace.Story holds everything the story puts in the world (the robot,
-- drones, NPCs, scrap) and, as attributes, the story state for the clients
-- (see StorySystem). Created on demand by whichever system needs it first.

local Workspace = game:GetService("Workspace")

local Folders = {}

function Folders.story(): Folder
	local existing = Workspace:FindFirstChild("Story")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "Story"
	folder.Parent = Workspace
	return folder
end

-- A sub-folder of Workspace.Story ("Drones", "Drops", "Npcs", ...).
function Folders.child(name: string): Folder
	local story = Folders.story()
	local existing = story:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = story
	return folder
end

return Folders
