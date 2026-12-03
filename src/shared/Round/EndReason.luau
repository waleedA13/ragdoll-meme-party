--!strict
-- Why a round ended, as published on ReplicatedStorage.RoundState.EndReason (#115). Pure, no services.
-- Only a short word of letters reaches clients, so a round can never put odd or player-written text on screen.
-- Spec: tests/unit/shared/Round/EndReason.spec.luau

local EndReason = {
	-- Playing ran out of time.
	TimeUp = "TimeUp",
	-- Published instead of a reason that isn't 1 to 20 letters.
	Ended = "Ended",
}

local MAX_LENGTH = 20

-- The reason if it's 1 to MAX_LENGTH ASCII letters, otherwise EndReason.Ended.
function EndReason.sanitize(reason: any): string
	if type(reason) == "string" and #reason <= MAX_LENGTH and string.match(reason, "^%a+$") then
		return reason
	end
	return EndReason.Ended
end

return table.freeze(EndReason)
