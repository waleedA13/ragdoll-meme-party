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
}

return table.freeze(Config)
