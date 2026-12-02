--!strict
-- Pure round-phase logic: Lobby -> Voting -> Playing -> Results -> Lobby.
-- No Roblox services here, so it can be unit tested without a running game.
-- RoundService (server) owns the real clock and player count and calls `tick` every frame.
-- Spec: tests/unit/shared/Round/RoundStateMachine.spec.luau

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

-- How long each phase lasts.
local function durationOf(phase: Phase, config: RoundConfig): number
	if phase == "Lobby" then
		return config.LobbySeconds
	elseif phase == "Voting" then
		return config.VoteSeconds
	elseif phase == "Playing" then
		return config.RoundSeconds
	else
		return config.ResultsSeconds
	end
end

local NEXT_PHASE: { [Phase]: Phase } = {
	Lobby = "Voting",
	Voting = "Playing",
	Playing = "Results",
	Results = "Lobby",
}

-- Returns the starting state: the Lobby, with the full lobby timer.
function RoundStateMachine.new(config: RoundConfig): State
	return { phase = "Lobby", timeLeft = config.LobbySeconds }
end

-- Returns the next state after `dt` seconds with `playerCount` players in the server.
-- Never changes `state`; always returns a new table.
function RoundStateMachine.tick(state: State, config: RoundConfig, dt: number, playerCount: number): State
	local timeLeft = state.timeLeft - dt
	if timeLeft > 0 then
		return { phase = state.phase, timeLeft = timeLeft }
	end

	-- The lobby waits (and restarts its timer) until enough players have joined.
	local nextPhase: Phase = NEXT_PHASE[state.phase]
	if state.phase == "Lobby" and playerCount < config.MinPlayers then
		nextPhase = "Lobby"
	end

	return { phase = nextPhase, timeLeft = durationOf(nextPhase, config) }
end

-- Ends Playing before its timer runs out (for example when one player is left standing): returns Results
-- with the full results timer, the same state a timed end gives. Any other phase is returned unchanged.
function RoundStateMachine.endPlaying(state: State, config: RoundConfig): State
	if state.phase ~= "Playing" then
		return state
	end
	return { phase = "Results", timeLeft = durationOf("Results", config) }
end

return RoundStateMachine
