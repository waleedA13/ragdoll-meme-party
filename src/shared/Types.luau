--!strict
-- Types shared by server and client. Keep edits small: both roles use this file.

-- What a round returns when it stops. Players who did not finish have 0 points.
export type RoundResults = {
	finishOrder: { Player },
	points: { [Player]: number },
}

-- Every round module (src/server/rounds/<RoundName>.luau) has this shape.
-- RoundService calls `start` when the phase becomes Playing and `stop` when it becomes Results.
export type Round = {
	name: string,
	start: (arena: Instance, players: { Player }) -> (),
	stop: () -> RoundResults,
}

-- The meme skin on a round. Asset ids are Group-owned Roblox asset ids; nil means the round's default.
-- `sfxIds` maps a sound's name in the round (for example "Hit") to its asset id.
export type RoundTheme = {
	id: string,
	displayName: string,
	propModelId: number?,
	musicId: number?,
	sfxIds: { [string]: number }?,
}

-- One round's settings (src/shared/Round/RoundDefinitions.luau). `id` matches the round module's `name`.
-- Without `durationSeconds` the round lasts Config.Round.RoundSeconds.
export type RoundDefinition = {
	id: string,
	displayName: string,
	durationSeconds: number?,
	minPlayers: number,
	theme: RoundTheme,
}

-- A player's `RoundStatus` attribute during a round (EliminationService). Nil: not in this round
-- (in the lobby, or joined after it started).
export type RoundStatus = "Alive" | "Eliminated"

return nil
