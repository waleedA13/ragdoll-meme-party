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
		CountOrange = rgb(255, 150, 60), -- countdown, 2 s left (between the reward yellow and danger red-orange)
		Danger = rgb(255, 85, 50), -- UiKit.Colors.Danger: countdown 1 s left, curve markers, lane-out
		Pin = rgb(250, 250, 250),
		PinStripe = rgb(255, 85, 50),
	},

	Wave = {
		WarnSeconds = 3, -- the "next wave" beat starts this long before a wave
		PillGap = 6, -- px between the round HUD pill and the counter
		PipSize = 22, -- px, one wave pip (44 px touch rule doesn't apply: nothing here is tappable)
		PopSeconds = 0.7, -- the wave-start pop (ball icon x balls) stays this long
		LaneOutSeconds = 2.2, -- "Off the lane!" under the ELIMINATED banner stays this long
		DotSize = 16, -- px, one countdown dot
	},

	-- The strike camera: an overlay on whatever camera the player has (never a CameraType switch).
	-- Weight 0 is the player's own camera, 1 is the strike shot.
	Shot = {
		BlendInSeconds = 0.25,
		HoldSeconds = 1.4, -- after the last strike, at full weight
		HandBackSeconds = 0.45, -- the normal blend back
		QuickHandBackSeconds = 0.2, -- when the player is back in danger or the round ends early
		MaxSeconds = 3.2, -- strikes close together extend the hold, never past this from the first one
		MinGapSeconds = 0.35, -- a strike sooner than this after the last one handled is dropped
		CooldownSeconds = 2, -- after a chain that reached MaxSeconds, the player's camera for at least this long
		FarStuds = 28, -- camera distance from the strike at the start of the dolly ...
		NearStuds = 20, -- ... and at the end
		HeightStuds = 9, -- above the strike position
		OrbitStartDegrees = 80, -- off the roll direction: from the side, so launched players cross the frame ...
		OrbitEndDegrees = 65, -- ... turning a little toward where they fly
		LookAheadStuds = 6, -- the shot looks this far past the strike, along the roll
		EndMarginStuds = 2, -- the camera stays this far inside the lane's far end (never in the pit curtain)
		AimSpeed = 50, -- studs/s: how fast the aim moves to a new strike position
		FovPushIn = 14, -- degrees narrower at full weight
		KickAttackSeconds = 0.1, -- the strike's FOV kick ramps in over this
		TrackRadius = 24, -- studs: a tagged ball this close to the strike position is the striking ball (its Hits)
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
		HitWindow = 0.5, -- s: the local ragdoll and a ball's Hits rising this close together are your hit
		ImpactScale = 1.3, -- ImpactBurst scale for another player's hit (white "shove" palette)
		OwnImpactScale = 1.6, -- ... and for your own hit
		OwnShake = 0.8, -- CameraShake on your own hit (a shove hit is 0.65 to 1)
		OwnShakeSeconds = 0.25,
		StrikeNearStuds = 120, -- a strike position farther than this from the lane is ignored
	},
}

return table.freeze(BowlingFxConfig)
