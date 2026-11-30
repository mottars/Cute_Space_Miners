--!strict
-- Attacking: the Attack action (left click, R2 or the Atacar button) swings
-- and tells the server where the camera looks ("Combat.Attack"); holding it
-- keeps swinging. The server decides what gets hit and broadcasts
-- "Combat.Hit" (target, position, amount, result, from?), drawn here as
-- sparks, a damage number, a flash and, for shots, a beam.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Effects = require(Client:WaitForChild("Story"):WaitForChild("Effects"))

local COOLDOWN = 0.45 -- same as the server

local CombatController = {}

local attackRemote: RemoteEvent
local hitRemote: UnreliableRemoteEvent
local nextAttack = 0

local function attack()
	local now = os.clock()
	if now < nextAttack or ActionInput.isBlocked() then
		return
	end
	local humanoid = CharacterState.humanoid
	if not humanoid or humanoid.Health <= 0 or not CharacterState.root then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	nextAttack = now + COOLDOWN
	CharacterState.playAction("Slash")
	attackRemote:FireServer(camera.CFrame.LookVector)
end

local function isFinite(vector: Vector3): boolean
	return vector.X == vector.X
		and vector.Y == vector.Y
		and vector.Z == vector.Z
		and vector.Magnitude < 1e7
end

local function onHit(
	target: unknown,
	position: unknown,
	amount: unknown,
	result: unknown,
	from: unknown
)
	if typeof(position) ~= "Vector3" or not isFinite(position) or typeof(result) ~= "string" then
		return
	end
	local damage = if typeof(amount) == "number" and amount == amount
		then math.floor(amount + 0.5)
		else 0

	if typeof(from) == "Vector3" and isFinite(from) then
		Effects.beam(from, position, Color3.fromRGB(150, 230, 255), 0.5, 0.12)
	end

	if result == "blocked" then
		Effects.burst(
			position,
			{ color = Color3.fromRGB(130, 200, 255), count = 14, speed = 10, light = 8 }
		)
		Effects.floatingText(position, "Escudo!", Color3.fromRGB(150, 215, 255), 0.9)
		return
	end

	local killed = result == "killed"
	Effects.burst(position, {
		color = if killed then Color3.fromRGB(255, 140, 210) else Color3.fromRGB(255, 236, 140),
		count = if killed then 26 else 12,
		speed = if killed then 16 else 11,
		light = 8,
	})
	if damage > 0 then
		Effects.floatingText(
			position,
			`-{damage}`,
			Color3.fromRGB(255, 240, 120),
			if killed then 1.2 else 1
		)
	end
	if typeof(target) == "Instance" and target:IsA("Model") and target.Parent then
		Effects.flash(target)
	end
end

function CombatController.init() end

function CombatController.start()
	-- Remotes are looked up in start(): Net.event may wait for the server.
	attackRemote = Net.event("Combat.Attack")
	hitRemote = Net.unreliable("Combat.Hit")
	hitRemote.OnClientEvent:Connect(onHit)
	ActionInput.onBegan("Attack", attack)
	-- Holding the button keeps swinging.
	RunService.Heartbeat:Connect(function()
		if ActionInput.isDown("Attack") then
			attack()
		end
	end)
end

return CombatController
