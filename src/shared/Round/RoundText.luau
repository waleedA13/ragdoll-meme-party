--!strict
-- Pure text for the round HUD: phase labels and the m:ss countdown.
-- No Roblox services here, so it can be unit tested without a running game.
-- Spec: tests/unit/shared/Round/RoundText.spec.luau

local RoundStateMachine = require(script.Parent.RoundStateMachine)

local LABELS: { [RoundStateMachine.Phase]: string } = {
	Lobby = "Lobby",
	Voting = "Vote!",
	Playing = "GO!",
	Results = "Results",
}

local RoundText = {}

-- The big text shown for a phase. A phase without a label shows its own name, so a new phase never blanks the HUD.
function RoundText.label(phase: string): string
	return LABELS[phase :: RoundStateMachine.Phase] or phase
end

-- `secondsLeft` as m:ss. Rounds up (so 0:00 only shows when time is really up) and never goes negative.
function RoundText.countdown(secondsLeft: number): string
	local total = math.max(0, math.ceil(secondsLeft))
	return string.format("%d:%02d", total // 60, total % 60)
end

return RoundText
