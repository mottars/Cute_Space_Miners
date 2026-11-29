--!strict
-- Server-side settings for every player's character.

local Players = game:GetService("Players")

local CharacterSystem = {}

local function onCharacterAdded(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		-- There is no world gravity, so a body falling apart on death would
		-- float away in pieces. Keep it in one piece instead.
		humanoid.BreakJointsOnDeath = false
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end
end

function CharacterSystem.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return CharacterSystem
