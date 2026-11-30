--!strict
-- The robot's pollution as this player feels it: near the drilling site the
-- picture turns grey-brown, dark smoke drifts around and walking gets a
-- little slower. All local (a ColorCorrectionEffect of our own, a smoke
-- emitter that follows the character, a speed multiplier).
--
-- Pollution.update(dt, strength 0..1, site?, radius)

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VectorMath = require(Shared:WaitForChild("Util"):WaitForChild("VectorMath"))

local Client = script.Parent.Parent
local CharacterState = require(Client:WaitForChild("Character"):WaitForChild("CharacterState"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local SPEED_REASON = "poluicao"
local SLOW_MULTIPLIER = 0.85
local SLOW_FROM = 0.3 -- haze strength that starts slowing the player
local FADE_SPEED = 1.2 -- how fast the local haze follows the real one
local HAZE_TINT = Color3.fromRGB(198, 180, 150)
local SMOKE_RATE = 16

local Pollution = {}

local effect: ColorCorrectionEffect? = nil
local smokePart: Part? = nil
local smoke: ParticleEmitter? = nil
local applied = 0
local slowed = false

local function ensureEffects(): (ColorCorrectionEffect, Part, ParticleEmitter)
	local correction = effect
	if not correction or not correction.Parent then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "StoryPollutionHaze"
		created.Parent = Lighting
		correction = created
		effect = created
	end
	local holder = smokePart
	local emitter = smoke
	if not holder or not holder.Parent or not emitter then
		local part = Effects.anchor(Vector3.zero)
		part.Name = "PollutionSmoke"
		part.Size = Vector3.new(48, 8, 48)
		local created = Instance.new("ParticleEmitter")
		created.Texture = Effects.Textures.Smoke
		created.Color = ColorSequence.new(Color3.fromRGB(92, 84, 80), Color3.fromRGB(60, 54, 56))
		created.Lifetime = NumberRange.new(3, 5)
		created.Speed = NumberRange.new(0.5, 2)
		created.SpreadAngle = Vector2.new(180, 180)
		created.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 3),
			NumberSequenceKeypoint.new(1, 9),
		})
		created.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		created.RotSpeed = NumberRange.new(-20, 20)
		created.Rate = 0
		created.Parent = part
		holder = part
		emitter = created
		smokePart = part
		smoke = created
	end
	return correction :: ColorCorrectionEffect, holder :: Part, emitter :: ParticleEmitter
end

local function setSlowed(value: boolean)
	if slowed ~= value then
		slowed = value
		CharacterState.setSpeedMultiplier(SPEED_REASON, if value then SLOW_MULTIPLIER else nil)
	end
end

function Pollution.update(dt: number, strength: number, site: Vector3?, radius: number)
	local root = CharacterState.root
	local target = 0
	if site and root and strength > 0 and radius > 0 then
		local distance = (root.Position - site).Magnitude
		-- Full inside the radius, fading out to nothing at 1.6 times it.
		target = strength * math.clamp((radius * 1.6 - distance) / (radius * 0.6), 0, 1)
	end
	applied += (target - applied) * math.min(dt * FADE_SPEED, 1)
	if applied < 0.005 and target == 0 then
		applied = 0
	end

	if applied <= 0 then
		local correction = effect
		if correction then
			correction.Enabled = false
		end
		local emitter = smoke
		if emitter then
			emitter.Rate = 0
		end
		setSlowed(false)
		return
	end

	local correction, holder, emitter = ensureEffects()
	correction.Enabled = true
	correction.TintColor = Color3.new(1, 1, 1):Lerp(HAZE_TINT, applied)
	correction.Saturation = -0.5 * applied
	correction.Brightness = -0.06 * applied
	correction.Contrast = 0.05 * applied
	if root then
		local up = CharacterState.up
		holder.CFrame =
			VectorMath.lookAlong(root.Position + up * 2, VectorMath.anyPerpendicular(up), up)
	end
	emitter.Rate = SMOKE_RATE * applied
	setSlowed(applied >= SLOW_FROM)
end

return Pollution
