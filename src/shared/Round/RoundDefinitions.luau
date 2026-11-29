--!strict
-- Every round's definition (Types.RoundDefinition). Shared, so clients can look up a round's or theme's
-- display name from the RoundState attributes RoundId and ThemeId.
-- A weekly meme is a new theme here, not a new round. Checked by RoundDefinition.loadAll when the server starts.

local Types = require(script.Parent.Parent.Types)

local definitions: { Types.RoundDefinition } = {
	{
		id = "SlipAndSlide",
		displayName = "Slip-and-Slide",
		-- No durationSeconds yet: it uses Config.Round.RoundSeconds until #16 tunes the run length.
		minPlayers = 2, -- same as Config.Round.MinPlayers; the lobby waits for 2 anyway
		theme = { id = "Classic", displayName = "Classic" },
	},
}

return table.freeze(definitions)
