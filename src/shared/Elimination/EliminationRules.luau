--!strict
-- Who is still in the round and the order players were knocked out in. Pure: no services, no yields.
-- EliminationService (server) wraps it with teleports and replication.
-- Spec: tests/unit/shared/Elimination/EliminationRules.spec.luau

export type Elimination<P> = { player: P, reason: string }

export type State<P> = {
	players: { P }, -- everyone who started the round, in starting order
	out: { [P]: boolean },
	order: { Elimination<P> }, -- first out first
}

local EliminationRules = {}

local MAX_REASON_LENGTH = 20
local GENERIC_REASON = "Out"

-- The reason if it is 1 to 20 ASCII letters, otherwise "Out". Only this reaches clients (Player.RoundStatusReason,
-- #98), so a round can never put odd or player-written text on screen.
function EliminationRules.sanitizeReason(reason: any): string
	if type(reason) == "string" and #reason <= MAX_REASON_LENGTH and string.match(reason, "^%a+$") then
		return reason
	end
	return GENERIC_REASON
end

-- Everyone in `players` starts alive. Anyone else (joined late) is never alive this round.
function EliminationRules.new<P>(players: { P }): State<P>
	return { players = table.clone(players), out = {}, order = {} }
end

function EliminationRules.isAlive<P>(state: State<P>, player: P): boolean
	return table.find(state.players, player) ~= nil and not state.out[player]
end

-- Returns true if `player` was alive and is now out. A second elimination, or one of a player who wasn't
-- in the round, changes nothing.
function EliminationRules.eliminate<P>(state: State<P>, player: P, reason: string): boolean
	if not EliminationRules.isAlive(state, player) then
		return false
	end
	state.out[player] = true
	table.insert(state.order, { player = player, reason = reason })
	return true
end

-- Players still in, in starting order.
function EliminationRules.alive<P>(state: State<P>): { P }
	local alive = {}
	for _, player in state.players do
		if not state.out[player] then
			table.insert(alive, player)
		end
	end
	return alive
end

-- Who went out, first out first. Scoring ranks players from the end of this list.
function EliminationRules.order<P>(state: State<P>): { Elimination<P> }
	return table.clone(state.order)
end

-- One or no players left: the round may end early (the round decides).
function EliminationRules.isLastStanding<P>(state: State<P>): boolean
	return #EliminationRules.alive(state) <= 1
end

return EliminationRules
