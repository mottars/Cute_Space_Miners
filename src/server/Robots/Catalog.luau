--!strict
-- Which alien robots live on each body, how they look and fight, and how
-- strong each level is.
--
-- The level of a body is its "chapter" in Data/bodies.json (Moon 2, Mars 3,
-- Mercury/Venus/Ceres/Psyche 4, Jupiter's moons 5, Saturn's 6, the outer
-- system 7, the Sun 8, the mothership 9). Health, damage, speed and how
-- long the warning before an attack lasts all come from the level, so the
-- same kind of robot is harder further from the Earth. From level 4 on,
-- every camp also has a bigger "chefe".
--
-- Kinds mix a way of moving with one or more attacks:
--   move   "hover"  flies at `height` over the ground
--          "walk"   hops along the ground
--          "burrow" digs under the ground toward you and pops up to attack
--          (it cannot be hit while underground)
--   attack "zap"    short electric zap up close
--          "beam"   a light ray: a thin line shows where it will go, then
--                   it fires along that line (step aside!)
--          "bomb"   a circle on the ground shows where a blob will land
--          "charge" a line shows the path, then the robot rushes along it
--          "slam"   a ring around the robot, then a shockwave (jump!)
--          "leap"   a circle under you, then the robot lands there

local Catalog = {}

export type Look = {
	shape: string, -- "ball" | "box" | "pill"
	colors: { Color3 }, -- body colors (one is picked per robot)
	accent: Color3, -- neon trims
	eye: Color3,
	extras: { string }, -- see Robots/Looks
	ghost: boolean?, -- see-through (until it attacks)
}

export type Kind = {
	id: string,
	move: string,
	height: number, -- hover height (studs above the ground)
	size: number, -- body diameter (studs)
	speed: number, -- chase speed at level 2 (studs/s)
	attacks: { string },
	look: Look,
}

export type Squad = {
	kind: string,
	name: string, -- shown over each robot
}

export type Level = {
	level: number,
	health: number,
	damage: number,
	speedScale: number,
	cooldown: number, -- seconds between attacks
	telegraph: number, -- seconds of warning before an attack lands
	aggro: number, -- studs: a player this close gets chased
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local PINK = rgb(255, 96, 210)
local VIOLET = rgb(196, 92, 255)

Catalog.kinds = {
	toupeira = {
		id = "toupeira",
		move = "burrow",
		height = 0,
		size = 3.6,
		speed = 10,
		attacks = { "zap" },
		look = {
			shape = "ball",
			colors = { rgb(214, 214, 226), rgb(196, 200, 214) },
			accent = rgb(120, 230, 255),
			eye = rgb(120, 230, 255),
			extras = { "drill", "legs" },
		},
	},
	espelho = {
		id = "espelho",
		move = "walk",
		height = 0,
		size = 3.8,
		speed = 7,
		attacks = { "beam", "zap" },
		look = {
			shape = "box",
			colors = { rgb(236, 226, 200), rgb(250, 214, 170) },
			accent = rgb(255, 170, 60),
			eye = rgb(255, 140, 40),
			extras = { "mirrors", "legs" },
		},
	},
	balao = {
		id = "balao",
		move = "hover",
		height = 6.5, -- low enough to hit with a hammer
		size = 3.2,
		speed = 7,
		attacks = { "bomb" },
		look = {
			shape = "ball",
			colors = { rgb(255, 226, 140), rgb(250, 240, 170) },
			accent = rgb(170, 255, 90),
			eye = rgb(140, 230, 60),
			extras = { "balloon" },
		},
	},
	tempestade = {
		id = "tempestade",
		move = "hover",
		height = 3.5,
		size = 3.4,
		speed = 12,
		attacks = { "charge", "zap" },
		look = {
			shape = "ball",
			colors = { rgb(236, 150, 110), rgb(222, 128, 96) },
			accent = rgb(255, 200, 120),
			eye = rgb(255, 90, 60),
			extras = { "whirl", "propeller" },
		},
	},
	saltador = {
		id = "saltador",
		move = "walk",
		height = 0,
		size = 3,
		speed = 9,
		attacks = { "leap", "zap" },
		look = {
			shape = "pill",
			colors = { rgb(176, 160, 150), rgb(160, 150, 146) },
			accent = rgb(255, 120, 200),
			eye = PINK,
			extras = { "legs", "antenna" },
		},
	},
	coletor = {
		id = "coletor",
		move = "walk",
		height = 0,
		size = 4.4,
		speed = 6,
		attacks = { "slam", "zap" },
		look = {
			shape = "box",
			colors = { rgb(200, 236, 255), rgb(220, 240, 255) },
			accent = rgb(110, 220, 255),
			eye = rgb(60, 190, 255),
			extras = { "tank", "legs", "flame" },
		},
	},
	magnetico = {
		id = "magnetico",
		move = "walk",
		height = 0,
		size = 4,
		speed = 7,
		attacks = { "beam", "slam" },
		look = {
			shape = "box",
			colors = { rgb(176, 180, 196), rgb(190, 176, 160) },
			accent = rgb(255, 80, 90),
			eye = rgb(255, 70, 80),
			extras = { "magnet", "legs" },
		},
	},
	sombra = {
		id = "sombra",
		move = "hover",
		height = 5,
		size = 4.2,
		speed = 13,
		attacks = { "charge" },
		look = {
			shape = "ball",
			colors = { rgb(120, 96, 80), rgb(150, 120, 96) },
			accent = rgb(255, 190, 120),
			eye = rgb(255, 210, 140),
			extras = { "fins" },
			ghost = true,
		},
	},
	lava = {
		id = "lava",
		move = "walk",
		height = 0,
		size = 3.8,
		speed = 8,
		attacks = { "bomb", "zap" },
		look = {
			shape = "ball",
			colors = { rgb(90, 70, 70), rgb(110, 76, 70) },
			accent = rgb(255, 120, 30),
			eye = rgb(255, 200, 60),
			extras = { "flame", "legs", "spikes" },
		},
	},
	perfurador = {
		id = "perfurador",
		move = "burrow",
		height = 0,
		size = 4,
		speed = 10,
		attacks = { "slam" },
		look = {
			shape = "pill",
			colors = { rgb(214, 236, 255), rgb(236, 220, 200) },
			accent = rgb(80, 200, 255),
			eye = rgb(60, 170, 255),
			extras = { "drill", "spikes" },
		},
	},
	bussola = {
		id = "bussola",
		move = "hover",
		height = 4,
		size = 3.6,
		speed = 10,
		attacks = { "beam", "zap" },
		look = {
			shape = "ball",
			colors = { rgb(200, 200, 230), rgb(214, 196, 236) },
			accent = rgb(90, 255, 200),
			eye = rgb(60, 240, 170),
			extras = { "dish", "propeller" },
		},
	},
	vigia = {
		id = "vigia",
		move = "walk",
		height = 0,
		size = 3.8,
		speed = 7,
		attacks = { "beam", "slam" },
		look = {
			shape = "pill",
			colors = { rgb(150, 140, 130), rgb(170, 160, 150) },
			accent = rgb(140, 255, 220),
			eye = rgb(140, 255, 220),
			extras = { "dish", "legs" },
		},
	},
	catador = {
		id = "catador",
		move = "hover",
		height = 3,
		size = 3.4,
		speed = 11,
		attacks = { "leap", "bomb" },
		look = {
			shape = "pill",
			colors = { rgb(255, 236, 190), rgb(240, 220, 170) },
			accent = rgb(255, 210, 90),
			eye = rgb(255, 170, 60),
			extras = { "tank", "propeller" },
		},
	},
	barco = {
		id = "barco",
		move = "hover",
		height = 2.5,
		size = 3.6,
		speed = 10,
		attacks = { "charge", "zap" },
		look = {
			shape = "ball",
			colors = { rgb(255, 200, 120), rgb(236, 180, 110) },
			accent = rgb(255, 150, 60),
			eye = rgb(255, 120, 60),
			extras = { "sail" },
		},
	},
	geiser = {
		id = "geiser",
		move = "burrow",
		height = 0,
		size = 3.8,
		speed = 11,
		attacks = { "slam", "zap" },
		look = {
			shape = "ball",
			colors = { rgb(255, 214, 230), rgb(240, 236, 250) },
			accent = rgb(170, 230, 255),
			eye = rgb(255, 120, 190),
			extras = { "spikes", "flame" },
		},
	},
	mergulhador = {
		id = "mergulhador",
		move = "hover",
		height = 6,
		size = 4,
		speed = 12,
		attacks = { "charge", "bomb" },
		look = {
			shape = "pill",
			colors = { rgb(170, 236, 236), rgb(150, 220, 230) },
			accent = rgb(220, 255, 255),
			eye = rgb(90, 255, 240),
			extras = { "fins", "tank" },
		},
	},
	furacao = {
		id = "furacao",
		move = "hover",
		height = 5,
		size = 3.8,
		speed = 15,
		attacks = { "charge", "zap" },
		look = {
			shape = "ball",
			colors = { rgb(120, 150, 255), rgb(140, 170, 255) },
			accent = rgb(200, 240, 255),
			eye = rgb(200, 240, 255),
			extras = { "whirl", "fins" },
		},
	},
	batedor = {
		id = "batedor",
		move = "hover",
		height = 4,
		size = 3.8,
		speed = 12,
		attacks = { "beam", "bomb" },
		look = {
			shape = "box",
			colors = { rgb(236, 214, 196), rgb(214, 200, 236) },
			accent = rgb(255, 140, 200),
			eye = PINK,
			extras = { "dish", "fins" },
		},
	},
	guardiao = {
		id = "guardiao",
		move = "hover",
		height = 6,
		size = 4.4,
		speed = 13,
		attacks = { "beam", "bomb", "charge" },
		look = {
			shape = "ball",
			colors = { rgb(255, 236, 170), rgb(255, 220, 140) },
			accent = rgb(255, 150, 40),
			eye = rgb(255, 255, 200),
			extras = { "visor", "flame", "mirrors" },
		},
	},
	guarda_nave = {
		id = "guarda_nave",
		move = "hover",
		height = 4,
		size = 4,
		speed = 14,
		attacks = { "zap", "beam", "slam" },
		look = {
			shape = "box",
			colors = { rgb(206, 190, 255), rgb(190, 180, 240) },
			accent = VIOLET,
			eye = PINK,
			extras = { "visor", "antenna", "propeller" },
		},
	},
} :: { [string]: Kind }

-- The robots of each body (the Earth has the Escavador Colossal and its
-- drones instead). Names follow the "robot" entries of Data/bodies.json.
Catalog.bodies = {
	moon = { kind = "toupeira", name = "Robô-toupeira" },
	mars = { kind = "tempestade", name = "Robô de tempestade" },
	phobos = { kind = "saltador", name = "Saltador de Fobos" },
	deimos = { kind = "saltador", name = "Saltador de Deimos" },
	mercury = { kind = "espelho", name = "Sentinela espelhada" },
	venus = { kind = "balao", name = "Balão-robô" },
	ceres = { kind = "coletor", name = "Coletor de gelo" },
	psyche = { kind = "magnetico", name = "Minerador de metal" },
	jupiter = { kind = "sombra", name = "Sombra das nuvens" },
	io = { kind = "lava", name = "Robô de lava" },
	europa = { kind = "perfurador", name = "Perfurador de gelo" },
	ganymede = { kind = "bussola", name = "Robô-bússola" },
	callisto = { kind = "vigia", name = "Vigia das crateras" },
	saturn = { kind = "catador", name = "Catador dos anéis" },
	titan = { kind = "barco", name = "Robô-barco" },
	enceladus = { kind = "geiser", name = "Caçador de gêiser" },
	uranus = { kind = "mergulhador", name = "Mergulhador" },
	neptune = { kind = "furacao", name = "Robô-furacão" },
	triton = { kind = "geiser", name = "Robô-gêiser" },
	pluto = { kind = "batedor", name = "Batedor de Kuiper" },
	charon = { kind = "saltador", name = "Guarda de Caronte" },
	comet = { kind = "bussola", name = "Carona do cometa" },
	sun = { kind = "guardiao", name = "Guardião solar" },
	mothership = { kind = "guarda_nave", name = "Guarda da nave" },
} :: { [string]: Squad }

-- Health per level: about five hits of the weapon you can make by then.
local HEALTH = { 30, 60, 100, 150, 240, 380, 560, 850, 1200 }
local DAMAGE = { 8, 10, 13, 16, 20, 24, 28, 32, 36 }

Catalog.CHIEF_FROM_LEVEL = 4 -- camps get a chief from this level on
Catalog.CHIEF_HEALTH = 2.5
Catalog.CHIEF_DAMAGE = 1.4
Catalog.CHIEF_SIZE = 1.6

function Catalog.level(chapter: number): Level
	local level = math.clamp(math.floor(chapter), 1, #HEALTH)
	return {
		level = level,
		health = HEALTH[level],
		damage = DAMAGE[level],
		speedScale = 1 + 0.05 * (level - 2),
		cooldown = math.max(1.1, 2.5 - 0.15 * level),
		telegraph = math.max(0.45, 1.0 - 0.06 * level),
		aggro = 36 + 2 * level,
	}
end

return Catalog
