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

-- A player's `RoundStatus` attribute during a round (EliminationService). Nil: not in this round
-- (in the lobby, or joined after it started).
export type RoundStatus = "Alive" | "Eliminated"

return nil
