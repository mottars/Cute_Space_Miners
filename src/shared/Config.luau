--!strict
-- Tunable gameplay values. NOTE: replicated to clients, so nothing secret
-- here, and the server never trusts a client-reported value from this file.
--
-- Each system keeps its own tuning at the top of its own module; this file
-- holds only the values that several modules share.

return table.freeze({
	Gravity = table.freeze({
		-- 1 g in studs/s². Data/bodies.json gives gravity in g; multiply by
		-- this to get a body's SurfaceGravity attribute.
		OneG = 110,
	}),

	Movement = table.freeze({
		WalkSpeed = 22, -- studs/s on the ground
		GroundAcceleration = 14, -- how fast we reach WalkSpeed (higher = snappier)
		AirAcceleration = 4, -- steering while in the air
		JumpSpeed = 42, -- initial upward speed of a jump
		-- Jump speed follows gravity a little (speed x (g / 1 g)^this), so on
		-- light moons a jump is higher but not a long float, and on heavy
		-- worlds you can still jump. 0 = same speed everywhere (pure physics).
		JumpGravityExponent = 0.35,
		MaxFallSpeed = 150,
		HoverStiffness = 18, -- how firmly the character sticks to the ground
		GroundProbeExtra = 1.5, -- extra ray length below the feet to detect ground
		GroundSnap = 1.5, -- while on the ground, look this much farther down (slopes, bumps)
		GroundSmoothing = 22, -- how fast the hover follows bumps (lower = smoother)
		MaxHoverSpeed = 30, -- studs/s the hover may push the body up or down
		FallPoseDelay = 0.15, -- seconds in the air before the falling pose plays
		TurnResponsiveness = 25, -- how fast the body turns to face movement
		CoyoteTime = 0.12, -- you can still jump this long after leaving a ledge
		JumpBuffer = 0.12, -- a jump pressed this long before landing still counts
		JumpGrace = 0.2, -- after a jump, ignore the ground for this long

		DashSpeed = 75, -- studs/s during a dash
		DashDuration = 0.18, -- seconds
		DashCooldown = 0.6, -- seconds from the start of one dash to the next
		AirDashes = 1, -- dashes allowed before touching the ground again

		SwimSpeed = 14, -- studs/s along the water
		SwimUpSpeed = 18, -- studs/s while holding jump in water
		SwimSinkSpeed = 5, -- studs/s drifting down when not swimming up
		SwimAcceleration = 5,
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
		TouchSensitivity = 0.008, -- radians per pixel of finger drag
		PinchZoomSpeed = 0.08, -- studs per pixel of pinch
		StickSpeed = 3, -- radians/s with the gamepad right stick
		KeySpeed = 2.5, -- radians/s with the arrow keys
		UpFollow = 6, -- how fast the camera's "up" follows the planet surface
		FocusFollow = 18, -- how fast the camera catches up with the character
		FocusFollowVertical = 8, -- same, up and down (softens bumps and steps)
	}),
})
