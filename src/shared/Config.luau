--!strict
-- Tunable gameplay values. NOTE: replicated to clients, so nothing secret
-- here, and the server never trusts a client-reported value from this file.

return table.freeze({
	Movement = table.freeze({
		WalkSpeed = 22, -- studs/s on the ground
		GroundAcceleration = 14, -- how fast we reach WalkSpeed (higher = snappier)
		AirAcceleration = 4, -- steering while in the air
		JumpSpeed = 42, -- initial upward speed of a jump
		MaxFallSpeed = 150,
		HoverStiffness = 18, -- how firmly the character sticks to the ground
		GroundProbeExtra = 1.5, -- extra ray length below the feet to detect ground
		TurnResponsiveness = 25, -- how fast the body turns to face movement
		CoyoteTime = 0.12, -- you can still jump this long after leaving a ledge
		JumpBuffer = 0.12, -- a jump pressed this long before landing still counts
		JumpGrace = 0.2, -- after a jump, ignore the ground for this long
	}),

	Camera = table.freeze({
		Distance = 22,
		MinDistance = 8,
		MaxDistance = 50,
		ZoomStep = 3,
		FocusHeight = 2.5, -- look at a point this far above the character
		DefaultPitch = -0.35, -- radians, negative looks down at the character
		MinPitch = -1.25,
		MaxPitch = 0.5,
		MouseSensitivity = 0.005, -- radians per pixel
		StickSpeed = 3, -- radians/s with the gamepad right stick
		KeySpeed = 2.5, -- radians/s with the arrow keys
		UpFollow = 6, -- how fast the camera's "up" follows the planet surface
		FocusFollow = 18, -- how fast the camera catches up with the character
	}),
})
