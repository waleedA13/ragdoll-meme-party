--!strict
-- Shared placement rules for knockout rounds (Hot Potato, Rising Soup). Pure: no services, no yields, no clock.
--   Places are reverse order of going out. Players out at the same server time share the best place still open,
--   so the last players out together share 1st. Everyone still in at the end shares 1st. Players who left are
--   dropped: no place, and they don't count toward anyone else's.
--   Results turn places into points with the Slip-and-Slide table (Scoring.pointsFor). The finish order is
--   sorted by place, and players who share a place stay in starting order. Players with no place get 0.
-- Cost: fromOuts loops every player once per distinct out time, so it's quadratic in the player count. Fine for a
-- server's round; rework it before using it for much bigger lists.
-- Spec: tests/unit/shared/Round/Placements.spec.luau

local Scoring = require(script.Parent.Scoring)

-- A player who went out at server time `at`.
export type Out<P> = { player: P, at: number }

export type Results<P> = {
	finishOrder: { P },
	points: { [P]: number },
}

local Placements = {}

-- Each player's place (1 = first), for everyone in `everyone` who didn't leave.
function Placements.fromOuts<P>(everyone: { P }, outs: { Out<P> }, left: { [P]: boolean }): { [P]: number }
	local places: { [P]: number } = {}
	local outAt: { [P]: number } = {}
	for _, out in outs do
		outAt[out.player] = out.at
	end

	local nextPlace = 1
	for _, player in everyone do
		if not left[player] and outAt[player] == nil then
			places[player] = 1
			nextPlace += 1
		end
	end

	-- Latest group first. Players out at the same time share the best place still open.
	local times: { number } = {}
	for _, out in outs do
		if not table.find(times, out.at) then
			table.insert(times, out.at)
		end
	end
	table.sort(times, function(a, b)
		return a > b
	end)
	for _, at in times do
		local count = 0
		for _, player in everyone do
			if outAt[player] == at and not left[player] then
				places[player] = nextPlace
				count += 1
			end
		end
		nextPlace += count
	end
	return places
end

-- The round's finish order and points from each player's place. Players in `everyone` with no place get 0.
function Placements.toResults<P>(everyone: { P }, places: { [P]: number }): Results<P>
	local finishOrder: { P } = {}
	local points: { [P]: number } = {}
	local startIndex: { [P]: number } = {}
	for i, player in everyone do
		startIndex[player] = i
		points[player] = 0
		if places[player] then
			table.insert(finishOrder, player)
			points[player] = Scoring.pointsFor(places[player])
		end
	end
	table.sort(finishOrder, function(a, b)
		if places[a] ~= places[b] then
			return places[a] < places[b]
		end
		return startIndex[a] < startIndex[b]
	end)
	return { finishOrder = finishOrder, points = points }
end

return Placements
