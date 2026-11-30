--!strict
-- Plays the character's idle / walk / run / jump / fall / swim animations,
-- and one-shot arm swings (attack, mine, use).
--
-- Roblox's built-in "Animate" script decides what to play from the Humanoid
-- state, but our planet-gravity controller keeps the Humanoid in
-- PlatformStand, so Animate would freeze. This module takes over: it reuses
-- the avatar's own animations (so custom animation packs still work) and is
-- told the pose every frame by the controller.

local CharacterAnimator = {}
CharacterAnimator.__index = CharacterAnimator

export type Pose = "Idle" | "Walk" | "Run" | "Jump" | "Fall" | "Swim" | "SwimIdle"
export type ActionAnimation = "Slash" | "Lunge"

-- Which child of the Animate script holds each pose, and Roblox's default
-- R15 animation used when the avatar does not have one.
local POSE_SOURCES: { [Pose]: { slot: string, fallback: string } } = {
	Idle = { slot = "idle", fallback = "rbxassetid://507766666" },
	Walk = { slot = "walk", fallback = "rbxassetid://507777826" },
	Run = { slot = "run", fallback = "rbxassetid://507767714" },
	Jump = { slot = "jump", fallback = "rbxassetid://507765000" },
	Fall = { slot = "fall", fallback = "rbxassetid://507767968" },
	Swim = { slot = "swim", fallback = "rbxassetid://507784897" },
	SwimIdle = { slot = "swimidle", fallback = "rbxassetid://507785072" },
}

local ACTION_SOURCES: { [ActionAnimation]: { slot: string, fallback: string } } = {
	Slash = { slot = "toolslash", fallback = "rbxassetid://522635514" },
	Lunge = { slot = "toollunge", fallback = "rbxassetid://522638767" },
}

local LOOPED: { [Pose]: boolean } = {
	Idle = true,
	Walk = true,
	Run = true,
	Jump = false,
	Fall = true,
	Swim = true,
	SwimIdle = true,
}

local FADE_TIME = 0.15
-- Walk/run animations are authored for roughly this speed (studs/s).
local WALK_ANIMATION_SPEED = 10
local RUN_ANIMATION_SPEED = 16

type Self = {
	tracks: { [Pose]: AnimationTrack },
	actions: { [ActionAnimation]: AnimationTrack },
	pose: Pose?,
}

export type CharacterAnimator = typeof(setmetatable({} :: Self, CharacterAnimator))

local function findAnimationId(animate: Instance?, slot: string): string?
	if not animate then
		return nil
	end
	local container = animate:FindFirstChild(slot)
	if not container then
		return nil
	end
	local animation = container:FindFirstChildWhichIsA("Animation")
	if animation and animation.AnimationId ~= "" then
		return animation.AnimationId
	end
	return nil
end

function CharacterAnimator.new(character: Model, humanoid: Humanoid): CharacterAnimator
	local animate = character:FindFirstChild("Animate")
	-- Use the Humanoid's own Animator: animations played through it are
	-- replicated to other players. One made here on the client would not be.
	local animator = humanoid:WaitForChild("Animator", 5) :: Animator?
	assert(animator, "[CharacterAnimator] Humanoid has no Animator")

	-- Turn off Roblox's Animate script and stop whatever it was playing.
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = false
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		track:Stop(0)
	end

	local tracks: { [Pose]: AnimationTrack } = {}
	for pose, source in POSE_SOURCES do
		local animation = Instance.new("Animation")
		animation.AnimationId = findAnimationId(animate, source.slot) or source.fallback
		local track = animator:LoadAnimation(animation)
		track.Looped = LOOPED[pose]
		track.Priority = Enum.AnimationPriority.Core
		tracks[pose] = track
	end

	local actions: { [ActionAnimation]: AnimationTrack } = {}
	for name, source in ACTION_SOURCES do
		local animation = Instance.new("Animation")
		animation.AnimationId = findAnimationId(animate, source.slot) or source.fallback
		local track = animator:LoadAnimation(animation)
		track.Looped = false
		track.Priority = Enum.AnimationPriority.Action
		actions[name] = track
	end

	local self: Self = {
		tracks = tracks,
		actions = actions,
		pose = nil,
	}
	return setmetatable(self, CharacterAnimator)
end

-- Call every frame. `speed` is the character's speed along the ground.
function CharacterAnimator.update(self: CharacterAnimator, pose: Pose, speed: number)
	if pose ~= self.pose then
		local previous = self.pose
		if previous then
			self.tracks[previous]:Stop(FADE_TIME)
		end
		self.tracks[pose]:Play(FADE_TIME)
		self.pose = pose
	end

	if pose == "Walk" then
		self.tracks[pose]:AdjustSpeed(speed / WALK_ANIMATION_SPEED)
	elseif pose == "Run" then
		self.tracks[pose]:AdjustSpeed(speed / RUN_ANIMATION_SPEED)
	end
end

-- Plays a one-shot arm animation over the current pose.
function CharacterAnimator.playAction(
	self: CharacterAnimator,
	name: ActionAnimation,
	speed: number?
)
	local track = self.actions[name]
	if track then
		track:Play(0.05, 1, speed or 1)
	end
end

function CharacterAnimator.destroy(self: CharacterAnimator)
	for _, track in self.tracks do
		track:Stop(0)
		track:Destroy()
	end
	for _, track in self.actions do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(self.tracks)
	table.clear(self.actions)
	self.pose = nil
end

return CharacterAnimator
