--!strict
-- Studio only: a test rocket to visit the other worlds before the real
-- rocket exists (stage 3). "/foguete lua" builds a little rocket in front
-- of you; press "Lançar" and it flies up with you inside and lands you on
-- the destination (the same spots as "/ir").

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Gravity = require(Shared:WaitForChild("Gravity"))
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))

local DevSystem = require(script.Parent:WaitForChild("DevSystem"))
local NotifySystem = require(script.Parent:WaitForChild("NotifySystem"))
local TravelDevSystem = require(script.Parent:WaitForChild("TravelDevSystem"))

local RocketDevSystem = {}

local FLIGHT_SECONDS = 4
local FLIGHT_HEIGHT = 420 -- studs climbed before the jump to the destination
local IN_FRONT = 10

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

-- A cute rocket standing on `base` (UpVector = up).
local function buildRocket(base: CFrame, title: string): (Model, BasePart, ParticleEmitter)
	local model = Instance.new("Model")
	model.Name = "FogueteDeTeste"
	local upright = CFrame.Angles(0, 0, math.pi / 2) -- cylinders run along X
	local body = part(
		model,
		"Body",
		Enum.PartType.Cylinder,
		Vector3.new(14, 6, 6),
		base * CFrame.new(0, 9, 0) * upright,
		Color3.fromRGB(245, 245, 255)
	)
	part(
		model,
		"Stripe",
		Enum.PartType.Cylinder,
		Vector3.new(1.2, 6.2, 6.2),
		base * CFrame.new(0, 12, 0) * upright,
		Color3.fromRGB(255, 110, 140)
	)
	part(
		model,
		"Nose",
		Enum.PartType.Ball,
		Vector3.new(6, 6, 6),
		base * CFrame.new(0, 16, 0),
		Color3.fromRGB(255, 110, 140)
	)
	part(
		model,
		"Tip",
		Enum.PartType.Ball,
		Vector3.new(3, 3, 3),
		base * CFrame.new(0, 19, 0),
		Color3.fromRGB(255, 200, 90)
	)
	part(
		model,
		"Window",
		Enum.PartType.Ball,
		Vector3.new(2.6, 2.6, 2.6),
		base * CFrame.new(0, 11, -2.7),
		Color3.fromRGB(120, 220, 255),
		Enum.Material.Neon
	)
	for index = 0, 3 do
		local angle = index * math.pi / 2
		part(
			model,
			"Fin",
			Enum.PartType.Block,
			Vector3.new(0.6, 5, 3.4),
			base * CFrame.Angles(0, angle, 0) * CFrame.new(0, 3.5, 3.6),
			Color3.fromRGB(120, 140, 255)
		)
	end
	local nozzle = part(
		model,
		"Nozzle",
		Enum.PartType.Cylinder,
		Vector3.new(2, 4, 4),
		base * CFrame.new(0, 1.2, 0) * upright,
		Color3.fromRGB(150, 150, 170),
		Enum.Material.Metal
	)
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Fire"
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 110, 60))
	fire.LightEmission = 1
	fire.Size = NumberSequence.new(2.5, 0)
	fire.Lifetime = NumberRange.new(0.3, 0.6)
	fire.Speed = NumberRange.new(25, 35)
	fire.Rate = 120
	fire.EmissionDirection = Enum.NormalId.Left -- down, for an upright cylinder
	fire.Enabled = false
	fire.Parent = nozzle

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(220, 40)
	sign.StudsOffset = Vector3.new(0, 4, 0)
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
	return model, body, fire
end

local function launch(player: Player, rocket: Model, fire: ParticleEmitter, bodyId: string)
	if flying[player] then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return
	end
	flying[player] = true
	local start = rocket:GetPivot()
	local up = start.UpVector
	-- The player rides inside, by the window.
	local seat = start * CFrame.new(0, 10, 0)
	root.Anchored = true
	character:PivotTo(seat)
	fire.Enabled = true

	local elapsed = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		local t = math.min(elapsed / FLIGHT_SECONDS, 1)
		local lift = up * (FLIGHT_HEIGHT * t * t)
		local shake = CFrame.Angles(0, 0, math.sin(elapsed * 40) * 0.01)
		rocket:PivotTo((start + lift) * shake)
		if character.Parent then
			character:PivotTo(seat + lift)
		end
		if t >= 1 then
			connection:Disconnect()
			root.Anchored = false
			local message = TravelDevSystem.travel(player, { bodyId })
			if message then
				NotifySystem.send(player, message, "good")
			end
			rocket:Destroy()
			rockets[player] = nil
			flying[player] = nil
		end
	end)
end

local function spawnRocket(player: Player, args: { string }): string?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return "Seu personagem ainda não apareceu."
	end
	local bodyId, problem = TravelDevSystem.findBody(table.concat(args, " "))
	if #args == 0 or not bodyId then
		return problem or "Use /foguete <lugar>, por exemplo /foguete lua."
	end
	local body = GameData.bodies[bodyId]
	local old = rockets[player]
	if old then
		old:Destroy()
	end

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
	local base = Surface.standingCFrame(ground, up)

	local name = if body then body.name else bodyId
	local rocket, body_, fire = buildRocket(base, `🚀 Para: {name}`)
	rocket.Parent = Workspace
	rockets[player] = rocket

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Lançar"
	prompt.ObjectText = `Foguete para {name}`
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = body_
	prompt.Triggered:Connect(function(who: Player)
		if who == player then
			prompt.Enabled = false
			launch(player, rocket, fire, bodyId)
		end
	end)
	CollectionService:AddTag(rocket, "DevRocket")
	return `Foguete pronto! Chegue perto e segure E para lançar para {name}.`
end

function RocketDevSystem.init()
	DevSystem.register(
		"foguete",
		"Cria um foguete de teste para um lugar: /foguete lua, /foguete marte",
		spawnRocket
	)
end

function RocketDevSystem.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		local rocket = rockets[player]
		if rocket then
			rocket:Destroy()
		end
		rockets[player] = nil
		flying[player] = nil
	end)
end

return RocketDevSystem
