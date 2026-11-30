--!strict
-- Small client-side effects for mining and using items: a puff of
-- particles, a floating "+1 Pedra" and a little shake of a rock. Only the
-- local player sees them; nothing here touches the server.

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local Effects = {}

local BURST_GRAVITY = 30 -- studs/s² pulling the particles back to the ground

local burstPart: Part? = nil
local burstEmitter: ParticleEmitter? = nil
local shaking: { [Instance]: boolean } = {}

local function getEmitter(): (Part, ParticleEmitter)
	local part = burstPart
	local emitter = burstEmitter
	if part and emitter and part.Parent then
		return part, emitter
	end
	local newPart = Instance.new("Part")
	newPart.Name = "GameplayEffects"
	newPart.Anchored = true
	newPart.CanCollide = false
	newPart.CanQuery = false
	newPart.CanTouch = false
	newPart.Transparency = 1
	newPart.Size = Vector3.one * 0.5
	newPart.Parent = Workspace

	local newEmitter = Instance.new("ParticleEmitter")
	newEmitter.Enabled = false
	newEmitter.Lifetime = NumberRange.new(0.4, 0.8)
	newEmitter.Speed = NumberRange.new(8, 15)
	newEmitter.SpreadAngle = Vector2.new(180, 180)
	newEmitter.Size = NumberSequence.new(0.45, 0)
	newEmitter.Rotation = NumberRange.new(0, 360)
	newEmitter.RotSpeed = NumberRange.new(-180, 180)
	newEmitter.LightEmission = 0.3
	newEmitter.Parent = newPart

	burstPart = newPart
	burstEmitter = newEmitter
	return newPart, newEmitter
end

-- A puff of `count` particles in `color` at `position`; `up` is the local
-- "up" so they fall back toward the planet.
function Effects.burst(position: Vector3, color: Color3, count: number, up: Vector3)
	local part, emitter = getEmitter()
	part.Position = position
	emitter.Color = ColorSequence.new(color)
	emitter.Acceleration = -up * BURST_GRAVITY
	emitter:Emit(count)
end

-- "+1 Pedra" rising and fading over a point.
function Effects.floatingText(position: Vector3, text: string, color: Color3, up: Vector3)
	local anchor = Instance.new("Part")
	anchor.Name = "FloatingText"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position + up * 2
	anchor.Parent = Workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(180, 40)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Font
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.TextStrokeColor3 = Color3.fromRGB(40, 30, 70)
	label.Parent = billboard

	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { Position = anchor.Position + up * 3 }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1, function()
		anchor:Destroy()
	end)
end

-- A quick wobble of a rock or a part (only on this screen).
function Effects.shake(target: Instance)
	if shaking[target] or not (target:IsA("Model") or target:IsA("BasePart")) then
		return
	end
	shaking[target] = true
	task.spawn(function()
		local original = if target:IsA("Model")
			then target:GetPivot()
			else (target :: BasePart).CFrame
		local offsets = { 0.18, -0.14, 0.09, -0.05 }
		for _, amount in offsets do
			local wobble = original * CFrame.new(amount, 0, -amount * 0.5)
			if target:IsA("Model") then
				target:PivotTo(wobble)
			elseif target:IsA("BasePart") then
				target.CFrame = wobble
			end
			task.wait(0.035)
		end
		if target.Parent then
			if target:IsA("Model") then
				target:PivotTo(original)
			elseif target:IsA("BasePart") then
				target.CFrame = original
			end
		end
		shaking[target] = nil
	end)
end

return Effects
