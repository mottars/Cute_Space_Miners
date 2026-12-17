--!strict
-- Builds every celestial body except the Earth: the Sun, the planets and
-- their moons, Ceres and Psyche, the comet and the alien mothership, each
-- looking like its real counterpart in a cute, colourful way.
--
-- World (the conductor) makes a Model per body with a GravityCenter part and
-- two folders; the builders here dress it:
--   Ground       collidable parts you can stand on (spheres, craters, rocks)
--   Decorations  everything else: no collision, no raycasts
-- Builders: Sun, Rocky (inner worlds), Giants (gas and ice giants), Moons
-- (outer moons, Pluto and Charon), Comet and Mothership; Build has helpers.
--
-- Attributes set on each body Model (read by TravelDevSystem and the client
-- sky):
--   Axis             Vector3  unit: the north pole
--   Front            Vector3  unit, perpendicular to Axis: the side facing
--                             the Earth (planets) or the parent (moons)
--   VisualRadius     number   studs from the centre to the farthest visual
--                             (rings, corona, clouds, coma, portal)
--   LandingDirection Vector3  unit, from the centre: a nice sunlit spot
--   Built            boolean  true once the body is dressed
-- Bodies you cannot land on (the Sun and the giant planets) get a floating
-- viewpoint platform: the part Ground.Mirante.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SolarLayout = require(Shared:WaitForChild("SolarLayout"))
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local Types = require(script.Parent:WaitForChild("Types"))
local Build = require(script:WaitForChild("Build"))
local Comet = require(script:WaitForChild("Comet"))
local Giants = require(script:WaitForChild("Giants"))
local Moons = require(script:WaitForChild("Moons"))
local Mothership = require(script:WaitForChild("Mothership"))
local Rocky = require(script:WaitForChild("Rocky"))
local Sun = require(script:WaitForChild("Sun"))

local Bodies = {}

-- Up to this tilt the north pole leans toward the Earth (Saturn's rings open
-- toward us); past it the body lies on its side (Uranus).
local TILT_TOWARD_EARTH_LIMIT = 45

local BUILDERS: { [string]: (Build.Body) -> () } = {
	sun = Sun.build,
	mercury = Rocky.mercury,
	venus = Rocky.venus,
	moon = Rocky.moon,
	mars = Rocky.mars,
	phobos = Rocky.phobos,
	deimos = Rocky.deimos,
	ceres = Rocky.ceres,
	psyche = Rocky.psyche,
	jupiter = Giants.jupiter,
	saturn = Giants.saturn,
	uranus = Giants.uranus,
	neptune = Giants.neptune,
	io = Moons.io,
	europa = Moons.europa,
	ganymede = Moons.ganymede,
	callisto = Moons.callisto,
	titan = Moons.titan,
	enceladus = Moons.enceladus,
	triton = Moons.triton,
	pluto = Moons.pluto,
	charon = Moons.charon,
	comet = Comet.build,
	mothership = Mothership.build,
}

local function seedOf(id: string): number
	local seed = 7
	for index = 1, #id do
		seed = (seed * 31 + string.byte(id, index)) % 2147483647
	end
	return seed
end

local function flatten(vector: Vector3, axis: Vector3, fallback: Vector3): Vector3
	local flat = vector - axis * vector:Dot(axis)
	if flat.Magnitude < 1e-4 then
		flat = fallback - axis * fallback:Dot(axis)
	end
	if flat.Magnitude < 1e-4 then
		return VectorMath.anyPerpendicular(axis)
	end
	return flat.Unit
end

local function earthPosition(contexts: { Types.BodyContext }): Vector3
	local first = contexts[1]
	local solar = first and first.model.Parent
	local earth = solar and solar:FindFirstChild("earth")
	if earth and earth:IsA("Model") and earth.PrimaryPart then
		return earth.PrimaryPart.Position
	end
	return Vector3.zero
end

-- Bodies with a "detailRadius" in Data/bodies.json are dressed at that
-- smaller radius (where their craters, volcanoes and rocks were designed)
-- and then the whole body is scaled up to its real radius, so every detail
-- grows with it.
local function detailRadius(context: Types.BodyContext): number
	local detail = context.data.detailRadius
	if detail and detail > 0 and detail < context.radius then
		return detail
	end
	return context.radius
end

local function makeBody(
	context: Types.BodyContext,
	byId: { [string]: Types.BodyContext },
	earth: Vector3,
	frame: SolarLayout.Frame
): Build.Body
	local data = context.data
	local center = context.center
	local normal = frame.normal
	local toEarth = earth - center
	toEarth = if toEarth.Magnitude > 1e-3 then toEarth.Unit else -frame.towardSun
	local toSun = context.sunPosition - center
	toSun = if toSun.Magnitude > 1e-3 then toSun.Unit else -toEarth

	local axis = normal
	local tilt = data.tilt
	if tilt and tilt ~= 0 then
		local flatToEarth = flatten(toEarth, normal, frame.towardSun)
		local lean = flatToEarth
		if tilt > TILT_TOWARD_EARTH_LIMIT then
			-- Mostly sideways, opened a little toward the Earth.
			lean = (normal:Cross(flatToEarth) * math.cos(math.rad(30)) + flatToEarth * math.sin(
				math.rad(30)
			)).Unit
		end
		axis = (normal * math.cos(math.rad(tilt)) + lean * math.sin(math.rad(tilt))).Unit
	end

	local parentCenter: Vector3? = nil
	if data.parent == "earth" then
		parentCenter = earth
	elseif data.parent and data.parent ~= "sun" and byId[data.parent] then
		parentCenter = byId[data.parent].center
	end

	local faceToward = toEarth
	if parentCenter then
		faceToward = parentCenter - center
	elseif data.type == "cometa" or data.type == "alienigena" then
		faceToward = toSun
	end
	local front = flatten(faceToward, axis, frame.towardSun)
	local east = axis:Cross(front)

	local model = context.model
	local ground = model:FindFirstChild("Ground") :: Instance
	local decorations = model:FindFirstChild("Decorations") :: Instance

	return {
		context = context,
		id = context.id,
		data = data,
		center = center,
		radius = detailRadius(context),
		axis = axis,
		front = front,
		east = east,
		rotation = CFrame.fromMatrix(Vector3.zero, east, axis, front),
		light = frame.towardSun,
		toSun = toSun,
		parentCenter = parentCenter,
		ground = ground,
		decorations = decorations,
		rng = Random.new(seedOf(context.id)),
		visualRadius = detailRadius(context),
		landing = frame.towardSun,
	}
end

-- A plain ball, for unknown bodies or when a builder fails.
local function buildPlain(body: Build.Body)
	local color = Build.rgb(body.data.colors.surface, Color3.fromRGB(200, 200, 210))
	if body.data.walkable then
		local surface =
			Build.ball(body.ground, body.center, body.radius, color, Enum.Material.Concrete, true)
		surface.CastShadow = true
	else
		Build.ball(
			body.decorations,
			body.center,
			body.radius,
			color,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	body.landing = Build.litNear(body, body.front, 20)
end

local function scaleUp(body: Build.Body, factor: number)
	local model = body.context.model
	local holder = Instance.new("Model")
	holder.Name = "Scaling"
	local folders = { body.ground, body.decorations }
	for _, folder in folders do
		folder.Parent = holder
	end
	holder.WorldPivot = CFrame.new(body.center)
	holder.Parent = model
	local ok, message = pcall(function()
		holder:ScaleTo(factor)
	end)
	if not ok then
		warn(`[Bodies] {body.id} could not be scaled: {message}`)
	end
	for _, folder in folders do
		folder.Parent = model
	end
	holder:Destroy()
	body.visualRadius *= factor
	body.radius = body.context.radius
end

local function hasGround(body: Build.Body): boolean
	return body.ground:FindFirstChildWhichIsA("BasePart") ~= nil
end

function Bodies.buildAll(contexts: { Types.BodyContext })
	local byId: { [string]: Types.BodyContext } = {}
	for _, context in contexts do
		byId[context.id] = context
	end
	local first = contexts[1]
	if not first then
		return
	end
	local earth = earthPosition(contexts)
	local frame = SolarLayout.frame(first.sunPosition - earth)

	-- Frames first, so the client sky can orient its copies early.
	local bodies: { Build.Body } = {}
	for _, context in contexts do
		local body = makeBody(context, byId, earth, frame)
		context.model:SetAttribute("Axis", body.axis)
		context.model:SetAttribute("Front", body.front)
		context.model:SetAttribute("VisualRadius", body.context.radius)
		table.insert(bodies, body)
	end

	for _, body in bodies do
		local builder = BUILDERS[body.id] or buildPlain
		local ok, message = pcall(builder, body)
		if not ok then
			warn(`[Bodies] {body.id} could not be built: {message}`)
		end
		if body.data.walkable and not hasGround(body) then
			-- Never leave a walkable body without ground.
			buildPlain(body)
		end
		if body.radius < body.context.radius then
			scaleUp(body, body.context.radius / body.radius)
		end
		local model = body.context.model
		model:SetAttribute("VisualRadius", body.visualRadius)
		model:SetAttribute("LandingDirection", body.landing.Unit)
		model:SetAttribute("Built", true)
	end
end

return Bodies
