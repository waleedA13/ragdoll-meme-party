--!strict
-- Every round's definition (Types.RoundDefinition). Shared, so clients can look up a round's or theme's
-- display name from the RoundState attributes RoundId and ThemeId.
-- A weekly meme is a new theme here, not a new round. Checked by RoundDefinition.loadAll when the server starts.

local Types = require(script.Parent.Parent.Types)

local definitions: { Types.RoundDefinition } = {
	{
		id = "SlipAndSlide",
		displayName = "Slip-and-Slide",
		-- A run takes 20 to 30 s (#16). 45 s leaves room for a fall and a respawn without a long wait for
		-- fast finishers, since the round doesn't end when everyone has finished.
		durationSeconds = 45,
		minPlayers = 1, -- the race works solo; the lobby still waits for Config.Round.MinPlayers
		theme = { id = "Classic", displayName = "Classic" },
	},
	{
		id = "HotPotato",
		displayName = "Hot Potato",
		-- The 2-minute cap (Config.HotPotato.CapSeconds) plus room for one sudden-death cycle: worst case the
		-- deciding bang lands at 120 + 3 (BestOf3GapSeconds) + 12 (the shortest fuse plus jitter) = 135 s and the
		-- round ends itself 1.5 s later (OutDelaySeconds), at 136.5 s. 140 leaves 3.5 s for a server hitch.
		-- The round ends itself as soon as it's decided, so most rounds are far shorter.
		durationSeconds = 140,
		minPlayers = 2,
		theme = { id = "Potato", displayName = "Potato" },
	},
	{
		id = "RisingSoup",
		displayName = "Rising Soup",
		durationSeconds = 75, -- 7 rises; it ends sooner when 1 or 0 players are left (#96)
		minPlayers = 2,
		theme = { id = "Noodle", displayName = "Noodle" },
	},
	{
		id = "Bowling",
		displayName = "Ragdoll Bowling",
		durationSeconds = 56, -- 6 waves; the last ends at 56 s, so Results follow its last ball. Ends sooner at 1 or 0 left
		minPlayers = 2,
		theme = { id = "GooglyBall", displayName = "Googly Ball" },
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
