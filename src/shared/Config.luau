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
}

return table.freeze(Config)
