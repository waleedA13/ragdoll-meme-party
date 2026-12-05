--!strict
-- Pure text for the round HUD: phase labels, why the round ended, the m:ss countdown and the lobby's waiting text.
-- No Roblox services here, so it can be unit tested without a running game.
-- Spec: tests/unit/shared/Round/RoundText.spec.luau

local RoundStateMachine = require(script.Parent.RoundStateMachine)

local LABELS: { [RoundStateMachine.Phase]: string } = {
	Lobby = "Lobby",
	Voting = "Vote!",
	Playing = "GO!",
	Results = "Results",
}

-- RoundState.EndReason words (#115, Hot Potato #63) to the text shown during Results.
local END_REASONS: { [string]: string } = {
	LastStanding = "LAST ONE STANDING!",
	TimeUp = "TIME'S UP!",
	BestOfThree = "BEST OF 3!",
}

local RoundText = {}

-- The big text shown for a phase. A phase without a label shows its own name, so a new phase never blanks the HUD.
function RoundText.label(phase: string): string
	return LABELS[phase :: RoundStateMachine.Phase] or phase
end

-- Why the round ended, for the Results phase. Only text from END_REASONS is ever shown, never the raw
-- attribute, so a new server word shows "ROUND OVER!" until it's added here.
function RoundText.endReason(reason: any): string
	return type(reason) == "string" and END_REASONS[reason] or "ROUND OVER!"
end

-- `secondsLeft` as m:ss. Rounds up (so 0:00 only shows when time is really up) and never goes negative.
function RoundText.countdown(secondsLeft: number): string
	local total = math.max(0, math.ceil(secondsLeft))
	return string.format("%d:%02d", total // 60, total % 60)
end

-- The big text shown while the lobby waits for more players (RoundState.WaitingForPlayers).
function RoundText.waiting(): string
	return "Waiting for players"
end

-- Players in the server out of the players needed to start, as "1/2". Whole numbers, never below 0.
function RoundText.players(count: number, minPlayers: number): string
	return string.format("%d/%d", math.max(0, math.floor(count)), math.max(0, math.floor(minPlayers)))
end

return RoundText
