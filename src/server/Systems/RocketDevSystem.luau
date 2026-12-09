--!strict
-- Studio only: a test rocket to visit the other worlds before the real
-- rocket exists (stage 3). "/foguete lua" builds a little rocket in front
-- of you; walk to its door and hold E to get in. After a countdown it
-- flies up with you inside and lands you on the destination (the same
-- spots as "/ir").

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local RocketRide = require(Shared:WaitForChild("Util"):WaitForChild("RocketRide"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))
local TravelDevSystem = require(script.Parent:WaitForChild("TravelDevSystem"))

local RocketDevSystem = {}

local FLIGHT_SECONDS = 4
local FLIGHT_HEIGHT = 420 -- studs climbed before the jump to the destination
local IN_FRONT = 14
local COUNTDOWN = 3 -- seconds inside before take-off
local BODY_WIDTH = 10 -- the cabin fits a player
local BODY_LENGTH = 20
local BODY_BOTTOM = 3 -- the body stands on its fins
local SEAT_HEIGHT = 9 -- rider's body centre, above the ground

local rockets: { [Player]: Model } = {}
local flying: { [Player]: boolean } = {}

local function part(
	model: Model,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Shape = shape
	piece.Size = size
	piece.CFrame = cframe
	piece.Color = color
	piece.Material = material or Enum.Material.SmoothPlastic
	piece.Anchored = true
	piece.CanTouch = false
	piece.TopSurface = Enum.SurfaceType.Smooth
	piece.BottomSurface = Enum.SurfaceType.Smooth
	piece.Parent = model
	return piece
end

-- A cute rocket standing on `base` (UpVector = up), big enough to carry a
-- player in its cabin. Returns the model, the door (where the "Entrar"
-- prompt goes), the seat inside and the engine fire.
local function buildRocket(
	base: CFrame,
	title: string
): (Model, BasePart, BasePart, ParticleEmitter)
	local model = Instance.new("Model")
	model.Name = "FogueteDeTeste"
	local upright = CFrame.Angles(0, 0, math.pi / 2) -- cylinders run along X
	local white = Color3.fromRGB(245, 245, 255)
	local pink = Color3.fromRGB(255, 110, 140)
	local body = part(
		model,
		"Body",
		Enum.PartType.Cylinder,
		Vector3.new(BODY_LENGTH, BODY_WIDTH, BODY_WIDTH),
		base * CFrame.new(0, BODY_BOTTOM + BODY_LENGTH / 2, 0) * upright,
		white
	)
	part(
		model,
		"Stripe",
		Enum.PartType.Cylinder,
		Vector3.new(1.6, BODY_WIDTH + 0.3, BODY_WIDTH + 0.3),
		base * CFrame.new(0, BODY_BOTTOM + BODY_LENGTH - 5, 0) * upright,
		pink
	)
	local top = BODY_BOTTOM + BODY_LENGTH
	part(
		model,
		"Nose",
		Enum.PartType.Ball,
		Vector3.one * BODY_WIDTH,
		base * CFrame.new(0, top, 0),
		pink
	)
	part(
		model,
		"Tip",
		Enum.PartType.Ball,
		Vector3.one * 4,
		base * CFrame.new(0, top + BODY_WIDTH / 2 + 0.5, 0),
		Color3.fromRGB(255, 200, 90)
	)
	-- Round window on the front, at the rider's head.
	local window = part(
		model,
		"Window",
		Enum.PartType.Cylinder,
		Vector3.new(0.6, 3.6, 3.6),
		base * CFrame.new(0, SEAT_HEIGHT + 2.5, -BODY_WIDTH / 2) * CFrame.Angles(0, math.pi / 2, 0),
		Color3.fromRGB(120, 220, 255),
		Enum.Material.Glass
	)
	window.Transparency = 0.3
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(150, 230, 255)
	glow.Range = 8
	glow.Brightness = 1
	glow.Parent = window
	-- Door on the front, below the window.
	local door = part(
		model,
		"Door",
		Enum.PartType.Block,
		Vector3.new(4.4, 6.5, 0.6),
		base * CFrame.new(0, BODY_BOTTOM + 3.6, -BODY_WIDTH / 2 + 0.1),
		Color3.fromRGB(120, 140, 255)
	)
	part(
		model,
		"DoorKnob",
		Enum.PartType.Ball,
		Vector3.one * 0.7,
		door.CFrame * CFrame.new(1.4, 0, -0.4),
		Color3.fromRGB(255, 200, 90),
		Enum.Material.Metal
	)
	for index = 0, 3 do
		local angle = index * math.pi / 2 + math.pi / 4
		part(
			model,
			"Fin",
			Enum.PartType.Block,
			Vector3.new(0.8, 8, 4.5),
			base * CFrame.Angles(0, angle, 0) * CFrame.new(0, 4, BODY_WIDTH / 2 + 1.6),
			pink
		)
	end
	local nozzle = part(
		model,
		"Nozzle",
		Enum.PartType.Cylinder,
		Vector3.new(2.4, 6, 6),
		base * CFrame.new(0, BODY_BOTTOM - 1, 0) * upright,
		Color3.fromRGB(150, 150, 170),
		Enum.Material.Metal
	)
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Fire"
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 110, 60))
	fire.LightEmission = 1
	fire.Size = NumberSequence.new(3.5, 0)
	fire.Lifetime = NumberRange.new(0.3, 0.6)
	fire.Speed = NumberRange.new(25, 35)
	fire.Rate = 140
	fire.EmissionDirection = Enum.NormalId.Left -- down, for an upright cylinder
	fire.Enabled = false
	fire.Parent = nozzle

	-- Where the rider is kept during the trip (the client holds the body
	-- here; see Shared/Util/RocketRide).
	local seat = part(
		model,
		"Seat",
		Enum.PartType.Block,
		Vector3.new(2, 2, 1),
		base * CFrame.new(0, SEAT_HEIGHT, 0), -- facing the window
		white
	)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanQuery = false

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(220, 40)
	sign.StudsOffset = Vector3.new(0, 5, 0)
	sign.AlwaysOnTop = true
	sign.Adornee = model:FindFirstChild("Tip") :: BasePart
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = title
	label.Parent = sign
	sign.Parent = model

	model.PrimaryPart = body
	return model, door, seat, fire
end

-- Takes the player out of the rocket (the client lets go of the body).
local function leaveSeat(player: Player)
	local character = player.Character
	local value = character and character:FindFirstChild(RocketRide.VALUE_NAME)
	if value then
		value:Destroy()
	end
end

local function cleanup(player: Player)
	leaveSeat(player)
	local rocket = rockets[player]
	if rocket then
		rocket:Destroy()
	end
	rockets[player] = nil
	flying[player] = nil
end

local function launch(player: Player, rocket: Model, fire: ParticleEmitter, bodyId: string)
	local start = rocket:GetPivot()
	local up = start.UpVector
	fire.Enabled = true

	local elapsed = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		if rockets[player] ~= rocket or not rocket.Parent then
			connection:Disconnect()
			return
		end
		elapsed += dt
		local t = math.min(elapsed / FLIGHT_SECONDS, 1)
		local lift = up * (FLIGHT_HEIGHT * t * t)
		local shake = CFrame.Angles(0, math.sin(elapsed * 40) * 0.01, 0)
		rocket:PivotTo((start + lift) * shake)
		if t >= 1 then
			connection:Disconnect()
			leaveSeat(player)
			local message = TravelDevSystem.travel(player, { bodyId })
			if message then
				NotifySystem.send(player, message, "good")
			end
			cleanup(player)
		end
	end)
end

-- The player climbs in; after a short countdown the rocket takes off.
local function board(
	player: Player,
	rocket: Model,
	seat: BasePart,
	fire: ParticleEmitter,
	bodyId: string
)
	if flying[player] then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	flying[player] = true
	local value = Instance.new("ObjectValue")
	value.Name = RocketRide.VALUE_NAME
	value.Value = seat
	value.Parent = character
	humanoid.Died:Once(function()
		if rockets[player] == rocket then
			cleanup(player)
		end
	end)
	task.spawn(function()
		for count = COUNTDOWN, 1, -1 do
			if rockets[player] ~= rocket then
				return
			end
			NotifySystem.send(player, `🚀 {count}...`, "info")
			task.wait(1)
		end
		if rockets[player] == rocket then
			launch(player, rocket, fire, bodyId)
		end
	end)
end

local function spawnRocket(player: Player, args: { string }): string?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return "Seu personagem ainda não apareceu."
	end
	if flying[player] then
		return "Você já está num foguete!"
	end
	local bodyId, problem = TravelDevSystem.findBody(table.concat(args, " "))
	if #args == 0 or not bodyId then
		return problem or "Use /foguete <lugar>, por exemplo /foguete lua."
	end
	local body = GameData.bodies[bodyId]
	cleanup(player)

	local up = Gravity.upAt(root.Position, root.CFrame.UpVector)
	local forward = root.CFrame.LookVector - up * root.CFrame.LookVector:Dot(up)
	if forward.Magnitude < 0.1 then
		forward = root.CFrame.RightVector
	end
	local spot = root.Position + forward.Unit * IN_FRONT
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character :: Instance }
	local hit = Workspace:Raycast(spot + up * 20, -up * 60, params)
	local ground = if hit then hit.Position else spot - up * 3
	-- Door facing the player.
	local base = CFrame.lookAt(ground, ground - forward.Unit, up)

	local name = if body then body.name else bodyId
	local rocket, door, seat, fire = buildRocket(base, `🚀 Para: {name}`)
	rocket.Parent = Workspace
	rockets[player] = rocket

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Entrar"
	prompt.ObjectText = `Foguete para {name}`
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	prompt.Triggered:Connect(function(who: Player)
		if who == player then
			prompt.Enabled = false
			board(player, rocket, seat, fire, bodyId)
		end
	end)
	CollectionService:AddTag(rocket, "DevRocket")
	return `Foguete pronto! Chegue na porta e segure E para entrar e viajar para {name}.`
end

function RocketDevSystem.init()
	DevSystem.register(
		"foguete",
		"Cria um foguete de teste para um lugar: /foguete lua, /foguete marte",
		spawnRocket
	)
end

function RocketDevSystem.start()
	Players.PlayerRemoving:Connect(cleanup)
end

return RocketDevSystem
