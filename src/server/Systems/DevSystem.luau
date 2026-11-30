--!strict
-- Test commands for Roblox Studio only, typed in the chat:
--   /ajuda               lists the commands
--   /ir lua              teleports to a body (World registers it)
--   /dar picareta_pedra 1 gives an item (Gameplay registers it)
-- Systems add commands with DevSystem.register in their init().
--
-- SECURITY: everything here is switched off outside Studio. The remote is
-- not even created in a live server, and the handler checks again.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

export type Handler = (player: Player, args: { string }) -> string?

type Command = {
	description: string,
	handler: Handler,
}

local DevSystem = {}

DevSystem.enabled = RunService:IsStudio()

local commands: { [string]: Command } = {}

-- Adds a command. `name` has no slash ("ir"); the handler gets the words
-- after it and may return a message to show the player.
function DevSystem.register(name: string, description: string, handler: Handler)
	commands[string.lower(name)] = {
		description = description,
		handler = handler,
	}
end

local function reply(player: Player, text: string)
	Net.event("Notify.Show"):FireClient(player, text, "info")
end

local function run(player: Player, text: unknown)
	if not DevSystem.enabled or typeof(text) ~= "string" or #text > 200 then
		return
	end
	local words = string.split(string.lower(text), " ")
	local name = table.remove(words, 1) or ""
	name = string.gsub(name, "^/", "")
	local args = {}
	for _, word in words do
		if word ~= "" then
			table.insert(args, word)
		end
	end

	if name == "ajuda" or name == "help" then
		local names = {}
		for commandName, command in commands do
			table.insert(names, `/{commandName}: {command.description}`)
		end
		table.sort(names)
		reply(player, if #names > 0 then table.concat(names, "\n") else "Nenhum comando.")
		return
	end

	local command = commands[name]
	if not command then
		reply(player, `Comando desconhecido: /{name}. Use /ajuda.`)
		return
	end
	local ok, result = pcall(command.handler, player, args)
	if not ok then
		reply(player, `Erro em /{name}: {result}`)
	elseif typeof(result) == "string" then
		reply(player, result)
	end
end

function DevSystem.init()
	if not DevSystem.enabled then
		return
	end
	Net.event("Dev.Command").OnServerEvent:Connect(run)
end

-- Publishes the command names for the client to make chat commands.
-- Every system's init() has run by now, so all commands are registered.
function DevSystem.start()
	if not DevSystem.enabled then
		return
	end
	local names = {}
	for name in commands do
		table.insert(names, name)
	end
	table.insert(names, "ajuda")
	local folder = Instance.new("Folder")
	folder.Name = "DevCommands"
	for _, name in names do
		local value = Instance.new("StringValue")
		value.Name = name
		value.Value = commands[name] and commands[name].description or "lista os comandos"
		value.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

return DevSystem
