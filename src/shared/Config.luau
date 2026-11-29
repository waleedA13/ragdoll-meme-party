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
}

return table.freeze(Config)
