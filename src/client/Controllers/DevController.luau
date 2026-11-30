--!strict
-- In Roblox Studio only: turns chat commands like "/ir lua" into requests to
-- the server's DevSystem. Does nothing in a live game.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local DevController = {}

function DevController.start()
	if not RunService:IsStudio() then
		return
	end
	local remote = Net.event("Dev.Command")
	local folder = ReplicatedStorage:WaitForChild("DevCommands", 30)
	if not folder then
		return
	end

	local function addCommand(name: string)
		local command = Instance.new("TextChatCommand")
		command.Name = "Dev_" .. name
		command.PrimaryAlias = "/" .. name
		command.Triggered:Connect(function(_source: TextSource, text: string)
			remote:FireServer(text)
		end)
		command.Parent = TextChatService
	end

	for _, child in folder:GetChildren() do
		addCommand(child.Name)
	end
end

return DevController
