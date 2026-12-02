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
		minPlayers = 1, -- the race works solo; the lobby still waits for Config.Round.MinPlayers
		theme = { id = "Classic", displayName = "Classic" },
	},
}

-- Freeze every entry, theme and sound table, not just the list, so nothing can change a round at runtime.
for _, definition in definitions do
	if definition.theme.sfxIds then
		table.freeze(definition.theme.sfxIds)
	end
	table.freeze(definition.theme)
	table.freeze(definition)
end

return table.freeze(definitions)
