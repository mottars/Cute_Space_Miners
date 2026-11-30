--!strict
-- Colours and terrain materials of the Earth: a saturated, pastel and cute
-- palette. Terrain materials are referred to by a small number (an index
-- in Palette.TERRAIN) so the heightmap can store them compactly.

local Palette = {}

export type TerrainMaterial = {
	material: Enum.Material,
	color: Color3,
	under: number, -- material id a few studs below the surface
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
Palette.rgb = rgb

-- Terrain material ids.
Palette.GRASS = 1
Palette.LEAFY = 2
Palette.SAND = 3
Palette.SANDSTONE = 4
Palette.ROCK = 5
Palette.SLATE = 6
Palette.BASALT = 7
Palette.LAVA = 8
Palette.SNOW = 9
Palette.GLACIER = 10
Palette.ICE = 11
Palette.MUD = 12
Palette.GROUND = 13
Palette.SALT = 14
Palette.LIMESTONE = 15
Palette.PAVEMENT = 16
Palette.COBBLE = 17

Palette.TERRAIN = {
	{ material = Enum.Material.Grass, color = rgb(112, 216, 96), under = Palette.GROUND },
	{ material = Enum.Material.LeafyGrass, color = rgb(70, 184, 104), under = Palette.GROUND },
	{ material = Enum.Material.Sand, color = rgb(248, 224, 164), under = Palette.SANDSTONE },
	{ material = Enum.Material.Sandstone, color = rgb(238, 162, 124), under = Palette.SANDSTONE },
	{ material = Enum.Material.Rock, color = rgb(170, 162, 198), under = Palette.ROCK },
	{ material = Enum.Material.Slate, color = rgb(128, 122, 164), under = Palette.ROCK },
	{ material = Enum.Material.Basalt, color = rgb(92, 76, 106), under = Palette.BASALT },
	{ material = Enum.Material.CrackedLava, color = rgb(255, 120, 52), under = Palette.BASALT },
	{ material = Enum.Material.Snow, color = rgb(248, 252, 255), under = Palette.GLACIER },
	{ material = Enum.Material.Glacier, color = rgb(170, 222, 255), under = Palette.GLACIER },
	{ material = Enum.Material.Ice, color = rgb(198, 238, 255), under = Palette.GLACIER },
	{ material = Enum.Material.Mud, color = rgb(184, 122, 106), under = Palette.GROUND },
	{ material = Enum.Material.Ground, color = rgb(204, 154, 112), under = Palette.ROCK },
	{ material = Enum.Material.Salt, color = rgb(255, 244, 250), under = Palette.SANDSTONE },
	{ material = Enum.Material.Limestone, color = rgb(244, 238, 220), under = Palette.LIMESTONE },
	{ material = Enum.Material.Pavement, color = rgb(240, 226, 210), under = Palette.GROUND },
	{ material = Enum.Material.Cobblestone, color = rgb(218, 196, 188), under = Palette.GROUND },
} :: { TerrainMaterial }

-- Terrain water.
Palette.WATER_COLOR = rgb(46, 182, 236)

-- Parts.
Palette.LEAVES = {
	rgb(255, 153, 204), -- pink
	rgb(140, 235, 190), -- mint
	rgb(255, 190, 120), -- peach
	rgb(190, 160, 255), -- lavender
	rgb(255, 232, 110), -- lemon
	rgb(120, 220, 120), -- apple green
}
Palette.GREEN_LEAVES = {
	rgb(96, 206, 110),
	rgb(70, 186, 120),
	rgb(130, 222, 100),
}
Palette.PINE = {
	rgb(52, 160, 120),
	rgb(40, 140, 110),
	rgb(70, 176, 130),
}
Palette.FLOWERS = {
	rgb(255, 90, 140),
	rgb(255, 220, 60),
	rgb(120, 200, 255),
	rgb(255, 255, 255),
	rgb(200, 120, 255),
	rgb(255, 150, 90),
}
Palette.ROCKS = {
	rgb(176, 166, 200),
	rgb(156, 152, 176),
	rgb(196, 180, 172),
}
Palette.TRUNK = rgb(156, 104, 78)
Palette.DARK_TRUNK = rgb(120, 82, 66)
Palette.PALM_TRUNK = rgb(206, 160, 104)
Palette.WOOD = rgb(196, 140, 96)
Palette.LIGHT_WOOD = rgb(232, 190, 140)
Palette.WHITE = rgb(255, 252, 248)
Palette.CREAM = rgb(255, 244, 226)
Palette.STONE = rgb(214, 206, 222)
Palette.WARM_LIGHT = rgb(255, 214, 150)
Palette.WINDOW = rgb(255, 222, 150)
Palette.WATER_PART = rgb(110, 210, 255)

Palette.WALLS = {
	rgb(255, 214, 224), -- pink
	rgb(206, 236, 255), -- sky
	rgb(255, 240, 196), -- butter
	rgb(214, 246, 214), -- mint
	rgb(236, 220, 255), -- lilac
	rgb(255, 222, 196), -- peach
}
Palette.ROOFS = {
	rgb(255, 110, 140), -- strawberry
	rgb(90, 160, 255), -- blueberry
	rgb(255, 170, 60), -- orange
	rgb(160, 110, 230), -- grape
	rgb(70, 200, 160), -- mint
	rgb(255, 120, 90), -- coral
}

return Palette
