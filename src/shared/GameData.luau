--!strict
-- Typed, read-only access to the game data in Shared/Data.
--
-- The data lives in JSON files (Rojo turns each one into a ModuleScript), so
-- designers can change recipes, minerals and planets without touching code.
-- tools/validate_data.py checks the files and simulates the whole
-- progression; run it after every change.
--
-- Ids are lowercase Portuguese words without accents, e.g. "picareta_pedra".
-- Resources (things you collect) and items (things you build) share one id
-- space, so a recipe ingredient can be either.

local Data = script.Parent:WaitForChild("Data")

export type Color = { number } -- {r, g, b}, 0..255

export type Resource = {
	id: string,
	name: string,
	formula: string?,
	category: string, -- "organico" | "mineral" | "exotico"
	tier: number, -- minimum mining tier (see Item.stats.mining); 0 = bare hands
	rarity: number, -- 1 common .. 5 legendary
	bodies: { string },
	where: string, -- where to find it, for players
	discovers: string?, -- science learned the first time you collect it
	color: Color,
	description: string,
}

export type Learn = {
	type: string, -- "book" | "discover" | "research" | "feat"
	-- type "book": read it at a place
	book: string?,
	place: string?, -- "escola" | "biblioteca" | "universidade" | "estacao_espacial" | "base_lunar"
	-- type "discover": collect this resource
	resource: string?,
	-- type "research": spend these at a laboratory
	cost: { [string]: number }?,
	-- type "feat": do something a number of times
	feat: string?, -- e.g. "curar_animais"
	count: number?,
}

export type Science = {
	id: string,
	name: string,
	field: string,
	tier: number,
	requires: { string },
	description: string,
	learn: Learn,
}

export type ItemStats = {
	mining: number?, -- mining tier of a tool
	damage: number?,
	ranged: boolean?,
	stun: boolean?,
	heal: number?,
	plant: boolean?,
	collect: string?, -- resource it collects (e.g. a bucket collects "agua")
	light: boolean?,
	scan: boolean?,
	jetpack: boolean?,
	reach: { string }?, -- bodies a vehicle can fly to
	protects: { string }?, -- hazards a suit protects from
	regen: boolean?,
	oxygen: number?, -- seconds of oxygen
}

export type Item = {
	id: string,
	name: string,
	category: string,
	tier: number,
	station: string, -- "mao" | "bancada" | "fornalha" | "laboratorio" | "estaleiro"
	ingredients: { [string]: number },
	requires: { string }, -- sciences
	stats: ItemStats,
	description: string,
}

export type Robot = {
	name: string,
	description: string,
}

export type Body = {
	id: string,
	name: string,
	type: string,
	parent: string?,
	orbitDistance: number, -- studs from the parent's centre
	orbitAngle: number, -- degrees around the parent, in the ecliptic
	radius: number, -- studs
	-- Radius the body's details were designed at; it is built at this size
	-- and scaled up to `radius` (see World/Bodies).
	detailRadius: number?,
	gravity: number, -- surface gravity in g (see Config.Gravity.OneG)
	influence: number, -- sphere of influence, in body radii
	core: { k: number, q: number }, -- core radius fraction and density ratio
	walkable: boolean,
	style: string,
	colors: { surface: Color, accent: Color, atmosphere: Color? },
	rings: { inner: number, outer: number, color: Color }?,
	tilt: number?,
	hazards: { string },
	minerals: { string },
	robot: Robot?,
	facts: { string },
	chapter: number,
	reachedBy: string?,
	suit: string?,
}

local function load(name: string): any
	return require(Data:WaitForChild(name) :: ModuleScript) :: any
end

local function index<T>(list: { T }): { [string]: T }
	local byId: { [string]: T } = {}
	for _, entry in list do
		byId[(entry :: any).id] = entry
	end
	return byId
end

local resourceList: { Resource } = load("resources")
local scienceList: { Science } = load("sciences")
local itemList: { Item } = load("items")
local bodyList: { Body } = load("bodies")

local GameData = {}

-- Lists keep the order of the JSON files; maps are keyed by id.
GameData.resourceList = resourceList
GameData.scienceList = scienceList
GameData.itemList = itemList
GameData.bodyList = bodyList

GameData.resources = index(resourceList)
GameData.sciences = index(scienceList)
GameData.items = index(itemList)
GameData.bodies = index(bodyList)

function GameData.isResource(id: string): boolean
	return GameData.resources[id] ~= nil
end

function GameData.isItem(id: string): boolean
	return GameData.items[id] ~= nil
end

-- True for any id that can sit in an inventory.
function GameData.isThing(id: string): boolean
	return GameData.resources[id] ~= nil or GameData.items[id] ~= nil
end

-- Player-facing name of a resource, item, science or body.
function GameData.displayName(id: string): string
	local entry: any = GameData.resources[id]
		or GameData.items[id]
		or GameData.sciences[id]
		or GameData.bodies[id]
	return if entry then entry.name else id
end

local GREY = Color3.fromRGB(200, 200, 210)

local function toColor3(color: Color?): Color3
	if color and #color >= 3 then
		return Color3.fromRGB(color[1], color[2], color[3])
	end
	return GREY
end

-- A colour for icons and effects: resources have their own; items use a
-- colour per category.
local CATEGORY_COLORS: { [string]: Color3 } = {
	material = Color3.fromRGB(190, 200, 220),
	ferramenta = Color3.fromRGB(255, 200, 90),
	arma = Color3.fromRGB(255, 120, 120),
	traje = Color3.fromRGB(140, 220, 255),
	foguete = Color3.fromRGB(255, 160, 210),
	veiculo = Color3.fromRGB(200, 150, 255),
	estacao = Color3.fromRGB(170, 230, 150),
	construcao = Color3.fromRGB(230, 200, 160),
	consumivel = Color3.fromRGB(150, 240, 190),
}

function GameData.colorOf(id: string): Color3
	local resource = GameData.resources[id]
	if resource then
		return toColor3(resource.color)
	end
	local item = GameData.items[id]
	if item then
		return CATEGORY_COLORS[item.category] or GREY
	end
	return GREY
end

function GameData.bodyColor(bodyId: string, key: string?): Color3
	local body = GameData.bodies[bodyId]
	if not body then
		return GREY
	end
	local colors: any = body.colors
	return toColor3(colors[key or "surface"])
end

-- Mining tier of an item (0 when it is not a mining tool).
function GameData.miningTier(itemId: string?): number
	if not itemId then
		return 0
	end
	local item = GameData.items[itemId]
	if item and item.stats.mining then
		return item.stats.mining
	end
	return 0
end

-- Science ids that can be learned from a book at a place.
function GameData.booksAt(place: string): { Science }
	local found = {}
	for _, science in scienceList do
		if science.learn.type == "book" and science.learn.place == place then
			table.insert(found, science)
		end
	end
	return found
end

-- The science taught by collecting a resource for the first time, if any.
function GameData.discoveryOf(resourceId: string): Science?
	local resource = GameData.resources[resourceId]
	if resource and resource.discovers then
		return GameData.sciences[resource.discovers]
	end
	return nil
end

-- Items whose recipe is made at a station ("mao" means by hand).
function GameData.recipesAt(station: string): { Item }
	local found = {}
	for _, item in itemList do
		if item.station == station then
			table.insert(found, item)
		end
	end
	return found
end

-- Surface gravity of a body in studs/s².
function GameData.surfaceGravity(bodyId: string, oneG: number): number
	local body = GameData.bodies[bodyId]
	return if body then body.gravity * oneG else 0
end

table.freeze(GameData)

return GameData
