--!strict
-- Picks the next round. Pure: no services, no clock; randomness comes in as a function.
--   eligible: the rounds whose minPlayers fits the player count, in list order. If none fits (players left
--     during Voting), the one with the lowest minPlayers, so the loop always has a round to run.
--   pickRandom: one of the list, uniformly, from a random number in [0, 1).
-- RoundService uses both when Voting ends; a vote can replace pickRandom later.
-- Spec: tests/unit/shared/Round/RoundPicker.spec.luau

local RoundPicker = {}

function RoundPicker.eligible<T>(rounds: { T }, minPlayersOf: (T) -> number, playerCount: number): { T }
	local fits: { T } = {}
	local lowest: T? = nil
	local lowestNeeds = math.huge
	for _, round in rounds do
		local needs = minPlayersOf(round)
		if needs <= playerCount then
			table.insert(fits, round)
		end
		if needs < lowestNeeds then
			lowest, lowestNeeds = round, needs
		end
	end
	if #fits == 0 and lowest ~= nil then
		return { lowest }
	end
	return fits
end

function RoundPicker.pickRandom<T>(rounds: { T }, random: () -> number): T?
	if #rounds == 0 then
		return nil
	end
	local index = math.clamp(math.floor(random() * #rounds) + 1, 1, #rounds)
	return rounds[index]
end

return RoundPicker
