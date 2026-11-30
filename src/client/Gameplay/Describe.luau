--!strict
-- Player-facing texts built from the game data: how to learn a science,
-- where a station is needed, what an item does. All in Portuguese.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Tags = require(Shared:WaitForChild("Tags"))

local KnowledgeState = require(script.Parent:WaitForChild("KnowledgeState"))

local Describe = {}

-- Must match the server (Gameplay/Stations.RANGE).
Describe.STATION_RANGE = 12

local PLACES: { [string]: string } = {
	escola = "na escola",
	biblioteca = "na biblioteca",
	universidade = "na universidade",
	estacao_espacial = "na estação espacial",
	base_lunar = "na base lunar",
}

local FEATS: { [string]: string } = {
	curar_animais = "Cuide de animais feridos com bandagens",
}

-- Station order in the crafting menu.
Describe.STATIONS = { "mao", "bancada", "fornalha", "laboratorio", "estaleiro" }

local STATION_SHORT: { [string]: string } = {
	mao = "Mão",
	bancada = "Bancada",
	fornalha = "Fornalha",
	laboratorio = "Laboratório",
	estaleiro = "Plataforma",
}

function Describe.stationShort(stationId: string): string
	return STATION_SHORT[stationId] or GameData.displayName(stationId)
end

function Describe.stationName(stationId: string): string
	if stationId == "mao" then
		return "à mão"
	end
	return GameData.displayName(stationId)
end

function Describe.placeName(place: string?): string
	return if place then PLACES[place] or place else ""
end

-- "Terra" or "Lua e Marte"
function Describe.bodies(bodyIds: { string }): string
	local names = {}
	for _, bodyId in bodyIds do
		table.insert(names, GameData.displayName(bodyId))
	end
	if #names <= 1 then
		return names[1] or ""
	end
	local last = table.remove(names) :: string
	return `{table.concat(names, ", ")} e {last}`
end

local function names(ids: { string }): string
	local list = {}
	for _, id in ids do
		table.insert(list, GameData.displayName(id))
	end
	return table.concat(list, ", ")
end

-- "2 Barra de titânio, 4 Folha de grafeno"
function Describe.cost(cost: { [string]: number }): string
	local parts = {}
	for id, count in cost do
		table.insert(parts, `{count} {GameData.displayName(id)}`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

-- How to learn a science, in one or two short lines.
function Describe.howToLearn(science: GameData.Science): string
	local learn = science.learn
	local text: string
	if learn.type == "book" then
		text = `📖 Leia "{learn.book or science.name}" {Describe.placeName(learn.place)}`
	elseif learn.type == "discover" then
		local resourceId = learn.resource
		local resource = if resourceId then GameData.resources[resourceId] else nil
		if resource then
			text = `💎 Encontre {resource.name}: {resource.where} ({Describe.bodies(
				resource.bodies
			)})`
			if KnowledgeState.pending[science.id] then
				text ..= " — você já achou! Falta aprender o que vem antes."
			end
		else
			text = "💎 Descubra um mineral novo"
		end
	elseif learn.type == "research" then
		text = `🔬 Pesquise no Laboratório: {Describe.cost(learn.cost or {})}`
	elseif learn.type == "feat" then
		local feat = learn.feat or ""
		local done = math.min(KnowledgeState.feats[feat] or 0, learn.count or 1)
		text = `💖 {FEATS[feat] or feat}: {done}/{learn.count or 1}`
	else
		text = "Ainda é um mistério..."
	end
	local missing = {}
	for _, required in science.requires do
		if not KnowledgeState.knows(required) then
			table.insert(missing, required)
		end
	end
	if #missing > 0 then
		text ..= `\n🔒 Antes aprenda: {names(missing)}`
	end
	return text
end

-- What an item does, for the Mochila details ("⛏️ Minera nível 2").
function Describe.itemStats(id: string): string
	local item = GameData.items[id]
	if not item then
		return ""
	end
	local stats = item.stats
	local lines = {}
	if stats.mining then
		table.insert(lines, `⛏️ Minera nível {stats.mining}`)
	end
	if stats.damage then
		table.insert(lines, `⚔️ Dano {stats.damage}`)
	end
	if stats.heal then
		table.insert(lines, `💚 Cura {stats.heal}`)
	end
	local collect = stats.collect
	if collect then
		table.insert(lines, `🧺 Coleta {GameData.displayName(collect)}`)
	end
	if stats.light then
		table.insert(lines, "🔦 Ilumina")
	end
	if stats.scan then
		table.insert(lines, "📡 Mostra minerais por perto")
	end
	if stats.plant then
		table.insert(lines, "🌱 Planta uma árvore")
	end
	local reach = stats.reach
	if reach then
		table.insert(lines, `🚀 Leva até: {names(reach)}`)
	end
	local protects = stats.protects
	if protects then
		table.insert(lines, `🛡️ Protege de: {table.concat(protects, ", ")}`)
	end
	if stats.oxygen then
		table.insert(lines, `🎈 {stats.oxygen} s de oxigênio`)
	end
	return table.concat(lines, "   ")
end

-- The stations (by StationId) within reach of a point.
function Describe.stationsNear(position: Vector3): { [string]: boolean }
	local found: { [string]: boolean } = { mao = true }
	for _, station in CollectionService:GetTagged(Tags.Station) do
		local stationId = station:GetAttribute("StationId")
		if typeof(stationId) == "string" and not found[stationId] then
			local distance = math.huge
			if station:IsA("Model") then
				local cframe, size = station:GetBoundingBox()
				local localPoint = cframe:PointToObjectSpace(position)
				local half = size / 2
				local clamped = Vector3.new(
					math.clamp(localPoint.X, -half.X, half.X),
					math.clamp(localPoint.Y, -half.Y, half.Y),
					math.clamp(localPoint.Z, -half.Z, half.Z)
				)
				distance = (localPoint - clamped).Magnitude
			elseif station:IsA("BasePart") then
				distance = (station.Position - position).Magnitude - station.Size.Magnitude / 2
			end
			if distance <= Describe.STATION_RANGE then
				found[stationId] = true
			end
		end
	end
	return found
end

return Describe
