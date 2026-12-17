--!strict
-- Test travel (Studio only, through DevSystem):
--   /ir <lugar>   puts you on a body: "/ir lua", "/ir marte", "/ir júpiter",
--                 "/ir nave", "/ir cometa", "/ir terra"... Names or ids, any
--                 case, with or without accents; a unique start is enough.
--   /corpos       lists the places.
-- Bodies you cannot land on (the Sun and the giant planets) send you to
-- their floating viewpoint (the part Ground.Mirante, made by World/Bodies).
-- A safety net (always on) brings back anyone who ends up inside one of
-- those bodies.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))
local World = require(script.Parent:WaitForChild("World"))

local TravelDevSystem = {}

local RESCUE_INTERVAL = 0.5
local RESCUE_COOLDOWN = 3
local RESCUE_DEPTH = 0.97 -- fraction of the radius that counts as "inside"
local LIFT = 3 -- studs over the ground when you arrive
local MIN_PREFIX = 3

-- Extra names people may type.
local ALIASES: { [string]: string } = {
	nave = "mothership",
	navemae = "mothership",
	navealienigena = "mothership",
	alien = "mothership",
	cometa = "comet",
	psique = "psyche",
}

-- Accented letters (Unicode code points) and what they become.
local ACCENTS: { [number]: string } = {}
local function addAccents(letter: string, codepoints: { number })
	for _, codepoint in codepoints do
		ACCENTS[codepoint] = letter
		ACCENTS[codepoint - 32] = letter -- the upper case one
	end
end
addAccents("a", { 224, 225, 226, 227, 228 })
addAccents("c", { 231 })
addAccents("e", { 232, 233, 234, 235 })
addAccents("i", { 236, 237, 238, 239 })
addAccents("n", { 241 })
addAccents("o", { 242, 243, 244, 245, 246 })
addAccents("u", { 249, 250, 251, 252 })

-- "Júpiter" -> "jupiter", "Nave-mãe" -> "navemae".
local function normalize(text: string): string
	local letters: { string } = {}
	local ok = pcall(function()
		for _, codepoint in utf8.codes(text) do
			local mapped = ACCENTS[codepoint]
			if mapped then
				table.insert(letters, mapped)
			elseif codepoint < 128 then
				local character = string.lower(string.char(codepoint))
				if string.match(character, "%w") then
					table.insert(letters, character)
				end
			end
		end
	end)
	if not ok then
		-- Not valid UTF-8: keep the plain letters.
		local plain = string.gsub(string.lower(text), "[^%w]", "")
		return plain
	end
	return table.concat(letters)
end

local names: { [string]: string }? = nil

local function nameTable(): { [string]: string }
	local existing = names
	if existing then
		return existing
	end
	local built: { [string]: string } = {}
	for _, body in GameData.bodyList do
		built[normalize(body.id)] = body.id
		built[normalize(body.name)] = body.id
	end
	for alias, id in ALIASES do
		if GameData.bodies[id] then
			built[alias] = id
		end
	end
	names = built
	return built
end

-- The body id for what the player typed, or nil and a reason.
local function findBody(text: string): (string?, string?)
	local key = normalize(text)
	if key == "" then
		return nil, nil
	end
	local known = nameTable()
	local exact = known[key]
	if exact then
		return exact, nil
	end
	if #key < MIN_PREFIX then
		return nil, `Não conheço "{text}". Veja a lista com /corpos.`
	end
	local found: string? = nil
	for name, id in known do
		if string.sub(name, 1, #key) == key then
			if found and found ~= id then
				return nil, `"{text}" pode ser mais de um lugar. Escreva um pouco mais.`
			end
			found = id
		end
	end
	if not found then
		return nil, `Não conheço "{text}". Veja a lista com /corpos.`
	end
	return found, nil
end

-- Half the size of a part measured along a direction.
local function halfExtent(part: BasePart, direction: Vector3): number
	local cframe = part.CFrame
	local size = part.Size
	return (
		math.abs(cframe.RightVector:Dot(direction)) * size.X
		+ math.abs(cframe.UpVector:Dot(direction)) * size.Y
		+ math.abs(cframe.LookVector:Dot(direction)) * size.Z
	) / 2
end

-- Stands the character on `ground` with its feet toward the body.
local function placeCharacter(player: Player, ground: Vector3, up: Vector3): boolean
	local character = player.Character
	if not character then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart")) or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local unitUp = up.Unit
	local height = math.max(humanoid.HipHeight, 2) + root.Size.Y / 2 + LIFT
	character:PivotTo(Surface.standingCFrame(ground + unitUp * height, unitUp))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return true
end

local function bodyCenter(bodyId: string): Vector3?
	local context = World.getContext(bodyId)
	return if context then context.center else nil
end

-- Top of the floating viewpoint of a body you cannot land on.
local function viewpointSpot(bodyId: string): (Vector3?, Vector3?)
	local model = World.getBodyModel(bodyId)
	local center = bodyCenter(bodyId)
	local ground = model and model:FindFirstChild("Ground")
	local platform = ground and ground:FindFirstChild("Mirante")
	if not (center and platform and platform:IsA("BasePart")) then
		return nil, nil
	end
	local up = platform.Position - center
	if up.Magnitude < 1e-3 then
		return nil, nil
	end
	up = up.Unit
	return platform.Position + up * halfExtent(platform, up), up
end

-- On top of the Earth's spawn point.
local function earthSpot(): (Vector3?, Vector3?)
	local model = World.getBodyModel("earth")
	local center = bodyCenter("earth")
	if not (model and center) then
		return nil, nil
	end
	local spawn = model:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		local up = spawn.Position - center
		if up.Magnitude > 1e-3 then
			up = up.Unit
			return spawn.Position + up * halfExtent(spawn, up), up
		end
	end
	local ground = World.groundAt("earth", Vector3.yAxis)
	if ground then
		return ground, (ground - center).Unit
	end
	return nil, nil
end

-- A nice sunlit spot on a body you can walk on.
local function landingSpot(bodyId: string): (Vector3?, Vector3?)
	local model = World.getBodyModel(bodyId)
	local context = World.getContext(bodyId)
	if not (model and context) then
		return nil, nil
	end
	local direction = model:GetAttribute("LandingDirection")
	local up = if typeof(direction) == "Vector3" and direction.Magnitude > 0.5
		then direction.Unit
		else Lighting:GetSunDirection()
	local ground = World.groundAt(bodyId, up) or (context.center + up * context.radius)
	return ground, (ground - context.center).Unit
end

local function randomFact(bodyId: string): string?
	local body = GameData.bodies[bodyId]
	local facts = body and body.facts
	if not facts or #facts == 0 then
		return nil
	end
	return facts[math.random(1, #facts)]
end

local function cannotLandMessage(body: GameData.Body): string
	if body.id == "sun" then
		return "Não dá para pousar no Sol: é quente demais! Você está num mirante."
	elseif body.type == "gigante_gelo" then
		return `{body.name} é um gigante de gelo e gás, sem chão para pousar! Você está num mirante.`
	end
	return `{body.name} é feito de gás, não dá para pousar! Você está num mirante.`
end

-- Where a trip to a body ends: the ground point, its up and the arrival
-- message (or nil and a reason).
local function spotFor(bodyId: string): (Vector3?, Vector3?, string)
	local body = GameData.bodies[bodyId]
	if not body then
		return nil, nil, `Não conheço "{bodyId}".`
	end
	local ground: Vector3?, up: Vector3?
	local message: string
	if bodyId == "earth" then
		ground, up = earthSpot()
		message = "De volta para casa, na Terra!"
	elseif body.walkable then
		ground, up = landingSpot(bodyId)
		message = `Você chegou: {body.name}!`
	else
		ground, up = viewpointSpot(bodyId)
		message = cannotLandMessage(body)
	end
	if not (ground and up) then
		return nil, nil, `Não achei um lugar seguro em {body.name}.`
	end
	return ground, up, message
end

-- A "did you know?" about the body, on arrival.
local function sendFact(player: Player, bodyId: string)
	local fact = randomFact(bodyId)
	if fact then
		NotifySystem.send(player, `Você sabia? {fact}`, "science")
	end
end

local function travel(player: Player, args: { string }): string?
	if #args == 0 then
		return "Use /ir <lugar>, por exemplo /ir lua. A lista está em /corpos."
	end
	if not World.isReady() then
		return "O Sistema Solar ainda está sendo construído. Tente de novo já já!"
	end
	local typed = table.concat(args, " ")
	local bodyId, problem = findBody(typed)
	if not bodyId then
		return problem or "Use /ir <lugar>, por exemplo /ir lua."
	end
	local ground, up, message = spotFor(bodyId)
	if not (ground and up) then
		return message
	end
	if not placeCharacter(player, ground, up) then
		return "Seu personagem ainda não apareceu. Tente de novo!"
	end
	sendFact(player, bodyId)
	return message
end

local function listBodies(): string
	local list: { string } = {}
	for _, body in GameData.bodyList do
		table.insert(list, body.name)
	end
	return `Lugares: {table.concat(list, ", ")}. Use /ir <lugar>.`
end

-- The safety net: anyone deep inside the Sun or a giant planet goes back to
-- its viewpoint.
type Danger = { id: string, name: string, center: Vector3, radius: number }

local function dangers(): { Danger }
	local list: { Danger } = {}
	for _, body in GameData.bodyList do
		local context = World.getContext(body.id)
		if context and not body.walkable then
			table.insert(list, {
				id = body.id,
				name = body.name,
				center = context.center,
				radius = context.radius * RESCUE_DEPTH,
			})
		end
	end
	return list
end

local lastRescue: { [Player]: number } = {}

local function checkPlayer(player: Player, list: { Danger })
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local position = root.Position
	for _, danger in list do
		if (position - danger.center).Magnitude < danger.radius then
			local now = os.clock()
			if now - (lastRescue[player] or -math.huge) < RESCUE_COOLDOWN then
				return
			end
			local ground, up = viewpointSpot(danger.id)
			if ground and up and placeCharacter(player, ground, up) then
				lastRescue[player] = now
				NotifySystem.send(
					player,
					`Ops, você entrou em {danger.name}! De volta ao mirante.`,
					"warning"
				)
			end
			return
		end
	end
end

-- For other dev tools (the test rocket).
TravelDevSystem.travel = travel
TravelDevSystem.findBody = findBody
TravelDevSystem.spotFor = spotFor
TravelDevSystem.placeCharacter = placeCharacter
TravelDevSystem.sendFact = sendFact

function TravelDevSystem.init()
	DevSystem.register(
		"ir",
		"Viaja para um lugar: /ir lua, /ir marte, /ir nave, /ir terra...",
		travel
	)
	DevSystem.register("corpos", "Lista os lugares do /ir", function()
		return listBodies()
	end)
end

function TravelDevSystem.start()
	World.waitUntilReady()
	Players.PlayerRemoving:Connect(function(player)
		lastRescue[player] = nil
	end)
	local list = dangers()
	while true do
		task.wait(RESCUE_INTERVAL)
		for _, player in Players:GetPlayers() do
			checkPlayer(player, list)
		end
	end
end

return TravelDevSystem
