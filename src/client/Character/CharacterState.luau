--!strict
-- What the local player's character is doing right now, shared with other
-- client modules. GravityCharacterController writes it every physics step;
-- everyone else only reads it, or asks for changes through the functions.
--
--   local CharacterState = require(Client.Character.CharacterState)
--   local aim = CharacterState.facing    -- where the body faces
--   CharacterState.addImpulse(direction * 40) -- knock the character back
--   CharacterState.setSpeedMultiplier("poluicao", 0.6)
--   CharacterState.playAction("Slash")  -- swing animation

local CharacterState = {
	-- The current character's parts, nil while dead or not spawned.
	character = nil :: Model?,
	root = nil :: BasePart?,
	humanoid = nil :: Humanoid?,

	up = Vector3.yAxis, -- away from the planet
	facing = -Vector3.zAxis, -- along the ground, where the body faces
	gravity = Vector3.zero, -- gravity acceleration at the character, studs/s²
	grounded = false,
	swimming = false,
	dashing = false,
}

export type ActionAnimation = "Slash" | "Lunge"

local pendingImpulse = Vector3.zero
local speedMultipliers: { [string]: number } = {}
local actionPlayer: ((ActionAnimation, number?) -> ())? = nil

-- Adds a sudden change of velocity (knockback, explosions, bounce pads).
-- The controller applies it on the next physics step.
function CharacterState.addImpulse(velocity: Vector3)
	pendingImpulse += velocity
end

-- Used by the controller: takes the impulses added since the last step.
function CharacterState.takeImpulse(): Vector3
	local impulse = pendingImpulse
	pendingImpulse = Vector3.zero
	return impulse
end

-- Slows down or speeds up walking for a reason (nil removes it). All the
-- multipliers are multiplied together.
function CharacterState.setSpeedMultiplier(reason: string, multiplier: number?)
	speedMultipliers[reason] = multiplier
end

function CharacterState.speedMultiplier(): number
	local total = 1
	for _, multiplier in speedMultipliers do
		total *= multiplier
	end
	return total
end

-- Plays a one-shot arm animation on the character ("Slash" for attacking
-- and mining, "Lunge" for using items and dashing).
function CharacterState.playAction(name: ActionAnimation, speed: number?)
	local play = actionPlayer
	if play then
		play(name, speed)
	end
end

-- Used by the controller to connect playAction to the current animator.
function CharacterState.setActionPlayer(play: ((ActionAnimation, number?) -> ())?)
	actionPlayer = play
end

return CharacterState
