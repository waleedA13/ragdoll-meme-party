--!strict
-- Pure round-phase logic: Lobby -> Voting -> Playing -> Results -> Lobby.
-- No Roblox services here, so it can be unit tested without a running game.
-- RoundService (server) owns the real clock and player count and calls `tick` every frame.
--
-- STUB: the spec in tests/unit/shared/Round/RoundStateMachine.spec.luau is written first (TDD).
-- Replace the `error` calls with a real implementation until the spec passes.

export type Phase = "Lobby" | "Voting" | "Playing" | "Results"

export type RoundConfig = {
	LobbySeconds: number,
	VoteSeconds: number,
	RoundSeconds: number,
	ResultsSeconds: number,
	MinPlayers: number,
}

export type State = {
	phase: Phase,
	timeLeft: number,
}

local RoundStateMachine = {}

-- Returns the starting state: the Lobby, with the full lobby timer.
function RoundStateMachine.new(_config: RoundConfig): State
	error("RoundStateMachine.new is not implemented yet")
end

-- Returns the next state after `dt` seconds with `playerCount` players in the server.
-- Never changes `state`; always returns a new table.
function RoundStateMachine.tick(_state: State, _config: RoundConfig, _dt: number, _playerCount: number): State
	error("RoundStateMachine.tick is not implemented yet")
end

return RoundStateMachine
