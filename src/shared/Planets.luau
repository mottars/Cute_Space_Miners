--!strict
-- Celestial bodies of the solar system. For now, only the Earth and the Sun.
-- The Earth is tiny on purpose (Mario Galaxy / Little Prince style): you can
-- walk all the way around it in about 20 seconds.

export type PlanetDefinition = {
	name: string,
	position: Vector3,
	radius: number,
	surfaceGravity: number, -- studs/s²
	influenceRadius: number, -- gravity reaches zero this far from the centre
	groundColor: Color3,
	groundMaterial: Enum.Material,
	seed: number, -- makes decorations land in the same places every time
	trees: number,
	flowers: number,
	rocks: number,
	crystals: number,
}

export type StarDefinition = {
	name: string,
	radius: number,
	distance: number, -- from the Earth, placed along the Lighting sun direction
	color: Color3,
}

local Earth: PlanetDefinition = table.freeze({
	name = "Earth",
	position = Vector3.zero,
	radius = 70,
	surfaceGravity = 110,
	influenceRadius = 350,
	groundColor = Color3.fromRGB(110, 214, 92),
	groundMaterial = Enum.Material.Grass,
	seed = 2026,
	trees = 22,
	flowers = 70,
	rocks = 18,
	crystals = 8,
})

local Sun: StarDefinition = table.freeze({
	name = "Sun",
	radius = 320,
	distance = 4500,
	color = Color3.fromRGB(255, 196, 64),
})

return table.freeze({
	Earth = Earth,
	Sun = Sun,
})
