--!strict
-- Studio only: "/deus" turns god mode on and off ("/chaves" opens the
-- locked rooms). An invisible ForceField
-- in the character blocks Humanoid:TakeDamage, which every hazard in the
-- game uses (drones, the drill, lava). It is put back after a respawn.

local Players = game:GetService("Players")

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))

local GodModeDevSystem = {}

local FIELD_NAME = "ModoDeus"
local enabled: { [Player]: boolean } = {}

local function apply(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local field = character:FindFirstChild(FIELD_NAME)
	if enabled[player] and not field then
		local forceField = Instance.new("ForceField")
		forceField.Name = FIELD_NAME
		forceField.Visible = false
		forceField.Parent = character
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = humanoid.MaxHealth
		end
	elseif not enabled[player] and field then
		field:Destroy()
	end
end

local ROOMS = { "arquivo", "ala_avancada" }

local function giveKeys(player: Player): string?
	for _, room in ROOMS do
		player:SetAttribute("Unlocked_" .. room, true)
	end
	return "Você ganhou as chaves do Arquivo e da Ala Avançada 🗝️"
end

function GodModeDevSystem.init()
	DevSystem.register(
		"deus",
		"liga e desliga o modo deus (não toma dano)",
		function(player: Player): string?
			enabled[player] = not enabled[player]
			apply(player)
			return if enabled[player] then "Modo deus ligado 🛡️" else "Modo deus desligado"
		end
	)
	DevSystem.register("chaves", "abre o Arquivo e a Ala Avançada", giveKeys)
end

function GodModeDevSystem.start()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(apply, player)
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player: Player)
		enabled[player] = nil
	end)
end

return GodModeDevSystem
