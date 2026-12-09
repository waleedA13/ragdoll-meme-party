--!strict
-- Tuning for the Ragdoll Bowling client (#68): the wave counter, the strike banner and camera, and the ball
-- feedback. Client only; the server's numbers (waves, speeds, hits) stay in Config.Bowling.
-- Colours follow the vault's Signature Colour Language: yellow for the strike (a reward), red-orange for the
-- lane edges (danger), and the GooglyBall theme's violet on the ball, its trail and the wave icons.

local rgb = Color3.fromRGB

local BowlingFxConfig = {
	Colors = {
		Ball = rgb(140, 80, 255), -- GooglyBall theme violet
		Strike = rgb(255, 220, 90), -- HUD yellow (UiKit.Colors.Accent)
		Pin = rgb(250, 250, 250),
		PinStripe = rgb(255, 85, 50),
	},

	Wave = {
		WarnSeconds = 3, -- the "next wave" beat starts this long before a wave
		PillGap = 6, -- px between the round HUD pill and the counter
		PipSize = 22, -- px, one wave pip (44 px touch rule doesn't apply: nothing here is tappable)
		PopSeconds = 0.9, -- the wave-start pop (ball icon x balls) stays this long
		LaneOutSeconds = 2.2, -- "Off the lane!" under the ELIMINATED banner stays this long
		FaceDelaySeconds = 0.4, -- round start: wait for the server's move to a pin spot, then face up the lane
		FaceDistance = 12, -- studs behind the player
		FaceHeight = 4, -- studs above the player
	},

	-- The strike camera: an overlay on whatever camera the player has (never a CameraType switch).
	-- Weight 0 is the player's own camera, 1 is the strike shot.
	Shot = {
		BlendInSeconds = 0.25,
		HoldSeconds = 1.4, -- after the last strike, at full weight
		HandBackSeconds = 0.45, -- the normal blend back
		QuickHandBackSeconds = 0.2, -- when the player is back in danger, the round ends early, or a Punch takes over
		MaxSeconds = 3.2, -- strikes close together extend the hold, never past this from the first one
		FarStuds = 30, -- camera distance from the ball at the start of the push-in ...
		NearStuds = 17, -- ... and at the end
		HeightStuds = 7, -- above the ball's centre
		OrbitStartDegrees = 50, -- around the ball, from straight ahead of it
		OrbitEndDegrees = 15,
		FovPushIn = 14, -- degrees narrower at full weight
		TrackRadius = 24, -- studs: a tagged ball this close to the strike position is the one the camera follows
	},

	-- Strength: the strike grows with the players it hit (3 is the server's minimum, see Config.Bowling).
	Strike = {
		MaxCount = 8, -- more hits than this look the same
		BannerSeconds = 1.8,
		BaseScale = 1, -- banner scale at 3 hits ...
		ScalePerHit = 0.15, -- ... plus this per extra hit: 3 hits 1.0, 6 hits 1.45
		BurstBase = 1.6, -- ImpactBurst scale at 3 hits ...
		BurstPerHit = 0.35, -- ... 6 hits 2.65
		KickFov = 6, -- degrees narrower for a moment on each strike, at 3 hits ...
		KickFovPerHit = 2, -- ... 6 hits 12
		KickSeconds = 0.35,
		ShakeBase = 0.45, -- CameraShake intensity at 3 hits ...
		ShakePerHit = 0.1, -- ... 6 hits 0.75
		ShakeSeconds = 0.3,
		MegaFrom = 5, -- from this many hits the banner says MEGA STRIKE and turns white-hot
	},

	Ball = {
		TrailSeconds = 0.25, -- trail length behind a rolling ball
		HitMargin = 4, -- studs past a ball's surface where a fresh ragdoll counts as that ball's hit
		ImpactScale = 1.3, -- ImpactBurst scale for one hit (white "shove" palette: a hit, not a knockout)
	},
}

return table.freeze(BowlingFxConfig)
