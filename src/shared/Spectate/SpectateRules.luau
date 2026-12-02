--!strict
-- Pure rules for the spectate camera (SpectateController): when to spectate, who to watch next,
-- and where the overview camera sits. No Roblox services here, so it can be unit tested.
-- Spec: tests/unit/shared/Spectate/SpectateRules.spec.luau

export type Mode = "Off" | "Eliminated" | "Watching"

local SpectateRules = {}

SpectateRules.OVERVIEW_MIN_DISTANCE = 45 -- studs from the middle of the players
SpectateRules.OVERVIEW_MAX_DISTANCE = 160
local OVERVIEW_SPREAD_SCALE = 1.4 -- extra distance per stud of spread, so everyone stays in frame
-- Up and behind the middle (about 50 degrees down), so a kid who never turns the camera sees the round.
local OVERVIEW_DIRECTION = Vector3.new(0, 1.2, 1).Unit

-- `status` is the local player's RoundStatus attribute, `phase` RoundState.Phase, `aliveCount`
-- RoundState.AliveCount. Eliminated players get the banner; anyone else outside the round (a late joiner)
-- just watches, so a new player is never told they lost.
function SpectateRules.mode(status: any, phase: any, aliveCount: any): Mode
	if phase ~= "Playing" or status == "Alive" then
		return "Off"
	end
	if status == "Eliminated" then
		return "Eliminated"
	end
	if typeof(aliveCount) == "number" and aliveCount > 0 then
		return "Watching"
	end
	return "Off"
end

-- The option `step` places after `current` (1 next, -1 previous), wrapping at both ends.
-- Starts at the first option when `current` isn't in the list.
function SpectateRules.cycle<T>(options: { T }, current: T?, step: number): T?
	local index = if current ~= nil then table.find(options, current) else nil
	if index == nil then
		return options[1]
	end
	return options[(index - 1 + step) % #options + 1]
end

-- Keeps `current` if it's still an option (still alive), otherwise moves to the first one.
function SpectateRules.keep<T>(options: { T }, current: T?): T?
	if current ~= nil and table.find(options, current) then
		return current
	end
	return options[1]
end

-- A camera looking down at the middle of `positions`, far enough back to fit their spread.
function SpectateRules.overview(positions: { Vector3 }): CFrame?
	if #positions == 0 then
		return nil
	end
	local sum = Vector3.zero
	for _, position in positions do
		sum += position
	end
	local middle = sum / #positions
	local spread = 0
	for _, position in positions do
		spread = math.max(spread, (position - middle).Magnitude)
	end
	local distance = math.clamp(
		SpectateRules.OVERVIEW_MIN_DISTANCE + spread * OVERVIEW_SPREAD_SCALE,
		SpectateRules.OVERVIEW_MIN_DISTANCE,
		SpectateRules.OVERVIEW_MAX_DISTANCE
	)
	return CFrame.lookAt(middle + OVERVIEW_DIRECTION * distance, middle)
end

return SpectateRules
