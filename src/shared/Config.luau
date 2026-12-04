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
}

return table.freeze(Config)
