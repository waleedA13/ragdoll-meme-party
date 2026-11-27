--!strict
-- Pure round scoring: turns a finish order into points. No services, so it's easy to test.
-- Spec: tests/unit/shared/Round/Scoring.spec.luau

local PLACE_POINTS = { 10, 7, 5 }
local OTHER_FINISHER_POINTS = 2

local Scoring = {}

-- Points for a finishing place (1 = first). `nil` means the player did not finish.
function Scoring.pointsFor(place: number?): number
	if place == nil then
		return 0
	end
	return PLACE_POINTS[place] or OTHER_FINISHER_POINTS
end

-- Points for everyone who played. Players in `everyone` but not in `finishOrder` get 0.
function Scoring.fromFinishOrder<T>(finishOrder: { T }, everyone: { T }): { [T]: number }
	local points: { [T]: number } = {}
	for _, player in everyone do
		points[player] = 0
	end
	for place, player in finishOrder do
		points[player] = Scoring.pointsFor(place)
	end
	return points
end

return Scoring
