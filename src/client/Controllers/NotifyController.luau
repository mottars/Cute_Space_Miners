--!strict
-- Shows the messages that server systems send with the "Notify.Show" remote.
-- Server side: Net.event("Notify.Show"):FireClient(player, text, kind)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Notify = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Notify"))

local NotifyController = {}

function NotifyController.start()
	Net.event("Notify.Show").OnClientEvent:Connect(function(text: unknown, kind: unknown)
		if typeof(text) ~= "string" then
			return
		end
		Notify.show(text, if typeof(kind) == "string" then kind :: any else nil)
	end)
end

return NotifyController
