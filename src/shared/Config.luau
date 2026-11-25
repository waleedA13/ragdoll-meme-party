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
}

return table.freeze(Config)
