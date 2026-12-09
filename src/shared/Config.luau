--!strict
-- Shared constants used by both server and client.

local Config = {
	GameName = "Ragdoll Meme Party",
	Version = "0.0.1",

	Round = {
		LobbySeconds = 20,
		VoteSeconds = 10,
		RoundSeconds = 75,
		ResultsSeconds = 8,
		MinPlayers = 2,
	},

	Ragdoll = {
		RecoverSeconds = 3, -- how long a ragdoll lasts before getting up
		FallSpeedThreshold = 60, -- studs/s; landing faster than this ragdolls you
	},

	Knockback = {
		MaxImpulse = 200, -- studs/s; the biggest velocity change one hit can give, whatever the avatar's mass
		ImmunitySeconds = 0.5, -- after a hit, further hits on the same character are ignored for this long
		StunSeconds = 0.5, -- after a push without a ragdoll, the Humanoid stops steering for this long so the push carries
	},

	Shove = {
		MaxCharge = 1.5, -- seconds of holding; longer holds count as this, and a full charge also ragdolls
		CooldownSeconds = 0.6, -- between shoves, hit or whiff
		MaxRequestsPerSecond = 5, -- requests past this in one second are dropped before any other check
		Range = 7, -- studs from the shover's root to the target's root
		ConeHalfAngle = 50, -- degrees either side of where the shover faces, measured on flat ground
		MinHorizontal = 35, -- studs/s away from the shover at zero charge (a tap)
		MaxHorizontal = 90, -- studs/s at full charge
		MinLift = 15, -- studs/s up at zero charge, so the target leaves the ground
		MaxLift = 35, -- studs/s up at full charge
	},

	-- Hot Potato (#63). The fuse is hidden: clients never learn when it ends.
	HotPotato = {
		PassRange = 6, -- studs between the two players' roots for a pass (a server distance check, not Touched)
		PassCooldownSeconds = 0.5, -- the receiver holds it at least this long before passing on
		NoPassBackSeconds = 2, -- the receiver can't hand it straight back to the giver for this long
		FirstDealSeconds = 3, -- after Playing starts, so players can spread out
		CycleGapSeconds = 1.5, -- between an explosion and the next potato
		BestOf3GapSeconds = 3, -- the same in best of 3, where the exploded player stays in: time to land first
		StartFuseSeconds = 25, -- the first cycle's fuse, before jitter
		MinFuseSeconds = 10, -- the shortest fuse; sudden death uses it
		FuseShrinkPerCycle = 3, -- 25, 22, 19, ... 10: 8 players finish in about 2 minutes
		FuseJitterSeconds = 2, -- each fuse is random within this either side
		CapSeconds = 120, -- every holder explodes here; RoundDefinitions gives 140 s for sudden death
		SecondPotatoAtPlayers = 9, -- alive players from which a cycle deals a second potato
		WinPoints = 2, -- best of 3, only in rounds that start with exactly 2 players
		-- Anti-dodge: a player this far from where everyone started, for this long, counts as in pass range.
		OutOfBoundsRadius = 250, -- studs sideways from the center of the start
		OutOfBoundsHeight = 80, -- studs up from it; the explosion's launch peaks near 60 and only for a moment
		OutOfBoundsSeconds = 3, -- longer than a shove or a launch keeps anyone out
		PassPushHorizontal = 25, -- studs/s pushing the receiver away from the giver
		PassPushLift = 10, -- studs/s up on a pass
		ExplodeHorizontal = 40, -- studs/s sideways on the explosion, in a random direction
		ExplodeLift = 150, -- studs/s up on the explosion (Knockback.MaxImpulse caps the total at 200)
		OutDelaySeconds = 1.5, -- after an explosion, before the pad move; and after the round is decided, before it ends
	},

	RisingSoup = {
		RiseEverySeconds = 10, -- a rise starts this often, the first one this long into the round
		RiseStepStuds = 3, -- how far each rise lifts the soup
		RiseSeconds = 2, -- how long a rise takes
		SinkStudsPerSecond = 1.5, -- a platform with anyone on it sinks this fast
		MaxSinkStuds = 6, -- and no deeper
		RecoverStudsPerSecond = 1, -- an empty platform rises back this fast
		MaxTiltDegrees = 15, -- how far a fully sunk platform dips toward its players
		TiltDegreesPerSecond = 20, -- how fast it turns toward that (and back when empty)
		StandHeight = 6, -- a root up to this far above a platform's top counts as standing on it
		EdgeMargin = 1, -- studs past a platform's edge that still count as on it
		OutDelaySeconds = 1, -- from going under to the pad, so the splash is seen first
		NoRootGraceSeconds = 2, -- a round player with no HumanoidRootPart (loading) is skipped this long, then out
	},

	-- Friend referral badges (#87). Badge ids on RMP – Live come from the owner; nil turns that badge off.
	Referral = {
		JoinedFriendBadgeId = nil :: number?, -- "Joined a friend": the player who joined from an invite link
		BroughtFriendBadgeId = nil :: number?, -- "Brought a friend": the inviter, if in the same server
		CharacterWaitSeconds = 15, -- the check waits up to this long for the joiner's first character (toast in view)
		SecondReadDelaySeconds = 3, -- no referral in the join data yet: read it once more after this long
		AwardRetryDelays = { 5, 15 }, -- seconds before each new try when an award call errors; then give up
	},

	-- Ragdoll Bowling (#65). Waves start at 3, 12, 21, 30, 39 and 48 s and end 8 s later; the last at 56 s.
	Bowling = {
		WaveCount = 6,
		FirstWaveSeconds = 3, -- into the round, so players can look down the lane first
		WaveEverySeconds = 9, -- between wave starts
		WaveSeconds = 8, -- a wave's balls are removed this long after it starts
		FirstWaveBalls = 1,
		BallsPerWave = 1, -- more balls each wave: 1, 2, ... 6
		BallGapSeconds = 0.6, -- between a wave's balls leaving the ball end
		FirstWaveSpeed = 30, -- studs/s down the lane
		SpeedPerWave = 6, -- faster each wave: 30 ... 60
		CurveFromWave = 5, -- the last 2 waves curve
		-- Off-centre balls curve toward the lane's centre: about 12 to 15 studs of drift by the players' end, so a
		-- curving ball stays on a 40-stud lane (BowlingRules.spec checks the placeholder's spawns).
		CurveAcceleration = 6, -- studs/s of sideways speed gained per second of rolling
		MaxCurveSpeed = 10, -- studs/s sideways at most
		MaxActiveBalls = 8, -- balls rolling at once, whatever the waves ask for
		BallDiameter = 10, -- the placeholder ball's size; a ball from the arena keeps its own
		HitMargin = 1, -- studs past the ball's surface that still count as a hit
		HitQueryMaxParts = 64, -- character parts one ball's hit query returns at most
		StrikeMinHits = 3, -- players one ball has to hit for a strike
		HitHorizontal = 70, -- studs/s along the roll on a hit
		HitLift = 60, -- studs/s up on a hit (Knockback.MaxImpulse caps the total at 200)
		EdgeMargin = 3, -- studs past the lane's edge that still count as on it
		FallDepth = 6, -- a root this far below the lane's top is out, even inside its edges
		PointsPerWave = 2, -- per wave survived
		OutDelaySeconds = 1, -- from leaving the lane to the pad, so the flight is seen first
		NoRootGraceSeconds = 2, -- a round player with no HumanoidRootPart (loading) is skipped this long, then out
		-- After the server moves a player to a spawn, their client's old position can still arrive: lane-out waits
		-- until the server sees them within SettleRadius of it, for SettleSeconds at most (then once more).
		SettleSeconds = 2,
		SettleRadius = 6, -- studs
	},

	-- Client VFX (#161, src/client/vfx). Budgets from the vault's "VFX Budget for Mobile".
	Vfx = {
		Quality = 1, -- 0.25..1, scales every burst count; decoration layers drop below 0.55
		TouchQuality = 0.6, -- phones and tablets
		MaxLiveParticles = 900, -- PC; past 75 % of this, effects halve
		TouchMaxLiveParticles = 360,
		MaxActive = 10, -- one-shot effects alive at once (important ones bypass)
		CullDistance = 220, -- studs from the camera: others' effects are skipped
		LowDetailDistance = 160, -- studs: decoration off, counts halved
		MaxHitStopSeconds = 0.2,
	},

	-- First-minute tutorial (#163). The server takes only "skip" and "hint" from a client, rate limited here.
	Tutorial = {
		MinRequestGapSeconds = 0.5, -- between two "hint" requests (a skip has no gap, only the window count)
		MaxRequestsPerWindow = 8,
		RequestWindowSeconds = 10,
		PopSeconds = 0.35, -- card pop-in, Back easing (overshoot)
		PulseSeconds = 0.6, -- one beat of the target's glow and the icon's idle pulse
		SkipConfirmSeconds = 3, -- the second tap on skip must come within this
	},
}

return table.freeze(Config)
