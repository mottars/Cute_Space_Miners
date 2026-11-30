--!strict
-- Who lives in the village: names, where they work and how they look.
-- The ids match the NpcId attribute of the NpcSpawn markers.

export type Npc = {
	id: string,
	name: string,
	role: string, -- shown under the name
	skin: Color3,
	shirt: Color3,
	pants: Color3,
	hair: Color3,
	accent: Color3,
	height: number, -- body height scale (1 = adult)
	look: string, -- the little hat or hair piece: see NpcBuilder
}

local NpcData = {}

NpcData.list = {
	{
		id = "professora",
		name = "Professora Clara",
		role = "Escola",
		skin = Color3.fromRGB(241, 194, 160),
		shirt = Color3.fromRGB(255, 170, 200),
		pants = Color3.fromRGB(120, 110, 200),
		hair = Color3.fromRGB(120, 72, 44),
		accent = Color3.fromRGB(255, 120, 170),
		height = 1,
		look = "bun",
	},
	{
		id = "bibliotecario",
		name = "Seu Otto",
		role = "Biblioteca",
		skin = Color3.fromRGB(226, 176, 136),
		shirt = Color3.fromRGB(150, 196, 140),
		pants = Color3.fromRGB(110, 90, 70),
		hair = Color3.fromRGB(236, 236, 240),
		accent = Color3.fromRGB(110, 170, 110),
		height = 0.95,
		look = "beard",
	},
	{
		id = "cientista",
		name = "Dra. Estela",
		role = "Universidade",
		skin = Color3.fromRGB(150, 100, 72),
		shirt = Color3.fromRGB(246, 246, 252),
		pants = Color3.fromRGB(80, 110, 170),
		hair = Color3.fromRGB(40, 30, 40),
		accent = Color3.fromRGB(120, 220, 255),
		height = 1.02,
		look = "goggles",
	},
	{
		id = "ferreira",
		name = "Bia, a ferreira",
		role = "Oficina",
		skin = Color3.fromRGB(196, 140, 104),
		shirt = Color3.fromRGB(255, 160, 90),
		pants = Color3.fromRGB(90, 80, 90),
		hair = Color3.fromRGB(200, 80, 60),
		accent = Color3.fromRGB(255, 200, 90),
		height = 1.05,
		look = "helmet",
	},
	{
		id = "guarda_florestal",
		name = "Guarda Juca",
		role = "Floresta",
		skin = Color3.fromRGB(232, 186, 150),
		shirt = Color3.fromRGB(120, 170, 100),
		pants = Color3.fromRGB(150, 120, 80),
		hair = Color3.fromRGB(90, 60, 40),
		accent = Color3.fromRGB(190, 150, 90),
		height = 1.04,
		look = "ranger",
	},
	{
		id = "crianca",
		name = "Pipoca",
		role = "Praça",
		skin = Color3.fromRGB(246, 206, 176),
		shirt = Color3.fromRGB(255, 220, 90),
		pants = Color3.fromRGB(90, 170, 230),
		hair = Color3.fromRGB(250, 200, 110),
		accent = Color3.fromRGB(255, 110, 110),
		height = 0.7,
		look = "cap",
	},
} :: { Npc }

NpcData.byId = {} :: { [string]: Npc }
for _, npc in NpcData.list do
	NpcData.byId[npc.id] = npc
end

-- The NPC's name ("a professora" style names live in the dialogs).
function NpcData.nameOf(id: string): string
	local npc = NpcData.byId[id]
	return if npc then npc.name else id
end

return NpcData
