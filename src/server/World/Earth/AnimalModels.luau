--!strict
-- Cute animals made of plain parts. Each species is a list of pieces
-- around an invisible root box that stands on the ground (local -Z is the
-- front). AnimalSystem moves the root; every piece is welded to it.

local Palette = require(script.Parent:WaitForChild("Palette"))
local Parts = require(script.Parent:WaitForChild("Parts"))

local AnimalModels = {}

local rgb = Palette.rgb

type Piece = {
	shape: string, -- "ball" (size.X is the diameter), "egg", "block" or "cyl" (size.Y long)
	size: Vector3,
	at: Vector3,
	color: Color3,
	rot: Vector3?, -- degrees
	pair: boolean?, -- also mirrored to -x
}

export type Species = {
	size: Vector3, -- the root box; its bottom touches the ground
	speed: number, -- studs per second
	hop: number, -- bounce while walking
	health: number,
	roam: number, -- how far (studs) it wanders from home
	shore: boolean?, -- may step into shallow water
	sideways: boolean?, -- walks sideways (crabs)
	pieces: { Piece },
}

local EYE = rgb(50, 40, 70)
local CHEEK = rgb(255, 150, 180)
local V = Vector3.new

local function piece(
	shape: string,
	size: Vector3,
	at: Vector3,
	color: Color3,
	rot: Vector3?,
	pair: boolean?
): Piece
	return { shape = shape, size = size, at = at, color = color, rot = rot, pair = pair }
end

AnimalModels.SPECIES = {
	coelho = {
		size = V(1.6, 1.8, 2),
		speed = 5,
		hop = 0.9,
		health = 6,
		roam = 32,
		pieces = {
			piece("egg", V(1.6, 1.5, 2), V(0, -0.15, 0.1), rgb(255, 244, 248)),
			piece("ball", V(1.3, 0, 0), V(0, 0.55, -0.75), rgb(255, 244, 248)),
			piece(
				"egg",
				V(0.38, 1.35, 0.22),
				V(0.3, 1.45, -0.62),
				rgb(255, 244, 248),
				V(0, 0, -10),
				true
			),
			piece(
				"egg",
				V(0.2, 1, 0.1),
				V(0.3, 1.45, -0.74),
				rgb(255, 190, 210),
				V(0, 0, -10),
				true
			),
			piece("ball", V(0.26, 0, 0), V(0.3, 0.7, -1.33), EYE, nil, true),
			piece("ball", V(0.26, 0, 0), V(0.45, 0.42, -1.25), CHEEK, nil, true),
			piece("ball", V(0.2, 0, 0), V(0, 0.5, -1.4), rgb(255, 130, 160)),
			piece("ball", V(0.65, 0, 0), V(0, -0.1, 1.15), Palette.WHITE),
			piece("egg", V(0.5, 0.3, 0.9), V(0.45, -0.78, 0.1), rgb(255, 230, 238), nil, true),
		},
	},
	ovelha = {
		size = V(2.2, 2.4, 3),
		speed = 3,
		hop = 0.15,
		health = 10,
		roam = 30,
		pieces = {
			piece("egg", V(2.4, 2, 3), V(0, 0.1, 0), rgb(255, 252, 240)),
			piece("ball", V(1.3, 0, 0), V(-0.55, 1, -0.3), rgb(255, 252, 240)),
			piece("ball", V(1.3, 0, 0), V(0.5, 1, 0.45), rgb(255, 252, 240)),
			piece("egg", V(1.2, 1.3, 1.3), V(0, 0.6, -1.6), rgb(150, 130, 170)),
			piece("ball", V(0.8, 0, 0), V(0, 1.25, -1.45), rgb(255, 252, 240)),
			piece(
				"egg",
				V(0.7, 0.3, 0.35),
				V(0.72, 0.72, -1.5),
				rgb(150, 130, 170),
				V(0, 0, -15),
				true
			),
			piece("ball", V(0.24, 0, 0), V(0.3, 0.75, -2.2), EYE, nil, true),
			piece("ball", V(0.24, 0, 0), V(0.42, 0.45, -2.1), CHEEK, nil, true),
			piece("cyl", V(0.42, 0.9, 0.42), V(0.6, -0.75, -0.9), rgb(130, 110, 150), nil, true),
			piece("cyl", V(0.42, 0.9, 0.42), V(0.6, -0.75, 0.9), rgb(130, 110, 150), nil, true),
		},
	},
	cervo = {
		size = V(1.6, 3.2, 3),
		speed = 4.5,
		hop = 0.2,
		health = 10,
		roam = 45,
		pieces = {
			piece("egg", V(1.5, 1.4, 2.8), V(0, 0.2, 0.1), rgb(222, 156, 104)),
			piece("ball", V(0.38, 0, 0), V(0.38, 0.84, 0.2), Palette.WHITE, nil, true),
			piece("ball", V(0.34, 0, 0), V(0, 0.92, 0.8), Palette.WHITE),
			piece("egg", V(0.6, 1.3, 0.6), V(0, 1, -1), rgb(222, 156, 104), V(-25, 0, 0)),
			piece("egg", V(1, 1, 1.3), V(0, 1.75, -1.45), rgb(222, 156, 104)),
			piece(
				"egg",
				V(0.26, 0.7, 0.4),
				V(0.52, 2.15, -1.25),
				rgb(222, 156, 104),
				V(0, 0, -35),
				true
			),
			piece("ball", V(0.24, 0, 0), V(0.3, 1.9, -2.05), EYE, nil, true),
			piece("ball", V(0.24, 0, 0), V(0.4, 1.62, -1.95), CHEEK, nil, true),
			piece("ball", V(0.2, 0, 0), V(0, 1.62, -2.12), EYE),
			piece("cyl", V(0.36, 1.4, 0.36), V(0.45, -0.9, -0.9), rgb(190, 126, 84), nil, true),
			piece("cyl", V(0.36, 1.4, 0.36), V(0.45, -0.9, 0.9), rgb(190, 126, 84), nil, true),
			piece("ball", V(0.42, 0, 0), V(0, 0.6, 1.5), Palette.WHITE),
		},
	},
	raposa = {
		size = V(1.4, 1.8, 2.8),
		speed = 5.5,
		hop = 0.15,
		health = 8,
		roam = 45,
		pieces = {
			piece("egg", V(1.3, 1.1, 2.2), V(0, -0.05, 0.1), rgb(255, 150, 80)),
			piece("ball", V(1.2, 0, 0), V(0, 0.55, -1.1), rgb(255, 150, 80)),
			piece("egg", V(0.55, 0.45, 0.7), V(0, 0.4, -1.72), rgb(255, 240, 225)),
			piece("ball", V(0.22, 0, 0), V(0, 0.46, -2.08), EYE),
			piece(
				"egg",
				V(0.42, 0.75, 0.22),
				V(0.38, 1.25, -1.05),
				rgb(255, 150, 80),
				V(0, 0, -18),
				true
			),
			piece("ball", V(0.22, 0, 0), V(0.28, 0.75, -1.62), EYE, nil, true),
			piece("ball", V(0.24, 0, 0), V(0.42, 0.45, -1.55), CHEEK, nil, true),
			piece("egg", V(0.75, 0.75, 1.8), V(0, 0.25, 1.55), rgb(255, 150, 80), V(-28, 0, 0)),
			piece("ball", V(0.62, 0, 0), V(0, 0.62, 2.3), Palette.WHITE),
			piece("cyl", V(0.3, 0.7, 0.3), V(0.35, -0.58, -0.6), rgb(110, 70, 70), nil, true),
			piece("cyl", V(0.3, 0.7, 0.3), V(0.35, -0.58, 0.6), rgb(110, 70, 70), nil, true),
		},
	},
	pinguim = {
		size = V(1.4, 2.2, 1.4),
		speed = 2.5,
		hop = 0.25,
		health = 8,
		roam = 28,
		shore = true,
		pieces = {
			piece("egg", V(1.4, 2, 1.3), V(0, -0.05, 0), rgb(70, 80, 130)),
			piece("egg", V(1.1, 1.6, 1), V(0, -0.15, -0.22), Palette.WHITE),
			piece("ball", V(0.22, 0, 0), V(0.25, 0.62, -0.62), EYE, nil, true),
			piece("ball", V(0.24, 0, 0), V(0.4, 0.42, -0.5), CHEEK, nil, true),
			piece("egg", V(0.36, 0.2, 0.5), V(0, 0.42, -0.75), rgb(255, 170, 60)),
			piece("egg", V(0.2, 0.9, 0.5), V(0.72, -0.05, 0), rgb(70, 80, 130), V(0, 0, 18), true),
			piece("egg", V(0.42, 0.16, 0.62), V(0.3, -1.03, -0.3), rgb(255, 170, 60), nil, true),
		},
	},
	caranguejo = {
		size = V(2.2, 0.9, 1.6),
		speed = 3,
		hop = 0.1,
		health = 5,
		roam = 20,
		shore = true,
		sideways = true,
		pieces = {
			piece("egg", V(2, 0.9, 1.4), V(0, 0, 0), rgb(255, 110, 100)),
			piece("cyl", V(0.16, 0.5, 0.16), V(0.35, 0.6, -0.45), rgb(255, 110, 100), nil, true),
			piece("ball", V(0.36, 0, 0), V(0.35, 0.9, -0.45), Palette.WHITE, nil, true),
			piece("ball", V(0.18, 0, 0), V(0.35, 0.92, -0.6), EYE, nil, true),
			piece("ball", V(0.72, 0, 0), V(1.25, 0.1, -0.6), rgb(255, 130, 120), nil, true),
			piece(
				"block",
				V(0.8, 0.16, 0.16),
				V(1.05, -0.3, -0.1),
				rgb(240, 100, 95),
				V(0, 15, -25),
				true
			),
			piece(
				"block",
				V(0.8, 0.16, 0.16),
				V(1.05, -0.3, 0.35),
				rgb(240, 100, 95),
				V(0, -15, -25),
				true
			),
		},
	},
	lagarto = {
		size = V(1, 0.7, 2.6),
		speed = 6,
		hop = 0.05,
		health = 5,
		roam = 30,
		pieces = {
			piece("egg", V(0.9, 0.6, 1.8), V(0, 0, 0), rgb(120, 220, 150)),
			piece("egg", V(0.75, 0.55, 0.9), V(0, 0.1, -1.15), rgb(120, 220, 150)),
			piece("ball", V(0.2, 0, 0), V(0.28, 0.3, -1.35), EYE, nil, true),
			piece("egg", V(0.4, 0.35, 1.8), V(0, -0.05, 1.6), rgb(120, 220, 150), V(0, 15, 0)),
			piece(
				"egg",
				V(0.3, 0.25, 0.5),
				V(0.55, -0.22, -0.5),
				rgb(100, 200, 130),
				V(0, 30, 0),
				true
			),
			piece(
				"egg",
				V(0.3, 0.25, 0.5),
				V(0.55, -0.22, 0.5),
				rgb(100, 200, 130),
				V(0, -30, 0),
				true
			),
			piece("ball", V(0.3, 0, 0), V(0, 0.3, -0.2), rgb(255, 190, 90)),
			piece("ball", V(0.28, 0, 0), V(0, 0.28, 0.4), rgb(255, 190, 90)),
		},
	},
	camelo = {
		size = V(2, 4.6, 3.6),
		speed = 3,
		hop = 0.12,
		health = 14,
		roam = 50,
		pieces = {
			piece("egg", V(1.9, 1.7, 3.2), V(0, 0.6, 0.1), rgb(232, 186, 126)),
			piece("ball", V(1.3, 0, 0), V(0, 1.5, -0.45), rgb(232, 186, 126)),
			piece("ball", V(1.3, 0, 0), V(0, 1.5, 0.7), rgb(232, 186, 126)),
			piece("egg", V(0.7, 1.8, 0.7), V(0, 1.5, -1.7), rgb(232, 186, 126), V(-28, 0, 0)),
			piece("egg", V(0.9, 0.8, 1.4), V(0, 2.5, -2.3), rgb(232, 186, 126)),
			piece("ball", V(0.22, 0, 0), V(0.38, 2.7, -2.62), EYE, nil, true),
			piece("ball", V(0.24, 0, 0), V(0.42, 2.42, -2.6), CHEEK, nil, true),
			piece("egg", V(0.2, 0.38, 0.2), V(0.35, 2.95, -2.1), rgb(210, 160, 110), nil, true),
			piece("cyl", V(0.45, 2.2, 0.45), V(0.6, -1.15, -1), rgb(210, 160, 110), nil, true),
			piece("cyl", V(0.45, 2.2, 0.45), V(0.6, -1.15, 1), rgb(210, 160, 110), nil, true),
			piece("egg", V(0.2, 0.7, 0.2), V(0, 0.55, 1.75), rgb(210, 160, 110), V(20, 0, 0)),
		},
	},
} :: { [string]: Species }

local function make(
	model: Model,
	shape: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3
): BasePart
	if shape == "ball" then
		return Parts.ball(model, "Ball", size.X, cframe, color)
	elseif shape == "egg" then
		return Parts.ellipsoid(model, "Egg", size, cframe, color)
	elseif shape == "cyl" then
		return Parts.cylinder(model, "Cylinder", size.Y, size.X, cframe, color)
	end
	return Parts.block(model, "Block", size, cframe, color)
end

-- Builds an animal with its root at `cframe` (the middle of the root box).
-- Everything is still anchored; the caller unanchors once it is moving
-- the root. Returns the model and its root.
function AnimalModels.build(speciesId: string, cframe: CFrame): (Model, BasePart)
	local species = AnimalModels.SPECIES[speciesId]
	assert(species, `unknown animal {speciesId}`)
	local model = Instance.new("Model")
	model.Name = speciesId

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = species.size
	root.CFrame = cframe
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.Parent = model

	for index, spec in species.pieces do
		local rot = spec.rot or Vector3.zero
		local copies = if spec.pair then 2 else 1
		for copy = 1, copies do
			local mirror = if copy == 2 then -1 else 1
			local offset = CFrame.new(spec.at.X * mirror, spec.at.Y, spec.at.Z)
				* CFrame.Angles(math.rad(rot.X), math.rad(rot.Y) * mirror, math.rad(rot.Z) * mirror)
			local part = make(model, spec.shape, spec.size, cframe * offset, spec.color)
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = index == 1
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = part
			weld.Parent = part
		end
	end
	model.PrimaryPart = root
	return model, root
end

return AnimalModels
