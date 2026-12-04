--!strict
-- Hot Potato's rules. Pure: no services, no yields, no clock. The server round (HotPotatoRound) feeds it the
-- time, the players' positions and a random source, and acts on the events it returns.
--   A random alive player gets the potato at the start of each cycle. The holder passes it by getting within
--   PassRange of another alive player (a distance check, not Touched). Every new holder, dealt or passed, must
--   hold it for PassCooldownSeconds, and can't hand it straight back to the giver for NoPassBackSeconds.
--   The fuse is hidden and random: FuseJitterSeconds either side of a value that starts at StartFuseSeconds and
--   shrinks by FuseShrinkPerCycle each cycle, down to MinFuseSeconds. When it runs out the holder explodes.
--   A round that starts with exactly 2 players is best of 3: an explosion scores a point for the other player and
--   nobody is eliminated. Any other round eliminates the holder, down to 1 player, even when 2 are left.
--   At CapSeconds every holder explodes as usual. In an elimination round everyone still in shares 1st. In best
--   of 3 the higher score wins; a tie gets one sudden-death cycle with the shortest fuse.
--   From SecondPotatoAtPlayers alive players a cycle deals a second potato (elimination rounds only).
--   The next cycle is dealt CycleGapSeconds after the last bang, or BestOf3GapSeconds in best of 3, where the
--   exploded player is still in and needs time to land.
--   A player who stays out of bounds (more than OutOfBoundsRadius sideways or OutOfBoundsHeight up or down from the
--   center of where everyone started) for OutOfBoundsSeconds counts as in pass range of any holder, so flying or
--   teleporting away can't dodge the potato. A player really in range still comes first. A hidden player (the
--   server sees a living character with no root, e.g. a client deleted it) counts as out of bounds too.
-- Placement is reverse elimination order; players out at the same time (the same server step) share the best place
-- still open. The server removes players and steps the rules with the same time.
-- Players who left are dropped from the placements.
-- Spec: tests/unit/shared/Rounds/HotPotato/HotPotatoRules.spec.luau

export type Config = {
	PassRange: number,
	PassCooldownSeconds: number,
	NoPassBackSeconds: number,
	FirstDealSeconds: number,
	CycleGapSeconds: number,
	BestOf3GapSeconds: number,
	StartFuseSeconds: number,
	MinFuseSeconds: number,
	FuseShrinkPerCycle: number,
	FuseJitterSeconds: number,
	CapSeconds: number,
	SecondPotatoAtPlayers: number,
	WinPoints: number,
	OutOfBoundsRadius: number,
	OutOfBoundsHeight: number,
	OutOfBoundsSeconds: number,
}

export type Mode = "Elimination" | "BestOf3"

export type Event<P> = {
	kind: "Dealt" | "Passed" | "Exploded" | "Decided",
	slot: number?,
	holder: P?, -- Dealt, Exploded
	from: P?, -- Passed
	to: P?, -- Passed
	eliminated: boolean?, -- Exploded: true in elimination rounds
	scoredBy: P?, -- Exploded in best of 3: who got the point
}

type Potato<P> = {
	holder: P,
	explodesAt: number,
	canPassAt: number, -- the holder can't pass before this
	giver: P?,
	noPassBackUntil: number,
}

export type State<P> = {
	config: Config,
	players: { P }, -- everyone who started, in starting order
	mode: Mode,
	startedAt: number,
	out: { [P]: boolean },
	left: { [P]: boolean },
	outTimes: { { player: P, at: number } }, -- knocked out (not left), first out first
	center: Vector3?, -- where everyone started: the average of the first positions seen
	outOfBoundsSince: { [P]: number },
	cycle: number,
	suddenDeath: boolean,
	capped: boolean,
	decided: boolean,
	potatoes: { [number]: Potato<P>? }, -- by slot: 1, and 2 for the second potato
	nextDealAt: number?,
	scores: { [P]: number },
}

local SLOTS = 2

local HotPotatoRules = {}

-- The hidden fuse for `cycle`, `roll` (0 to 1) picking where it lands within the jitter window.
function HotPotatoRules.fuseFor(config: Config, cycle: number, suddenDeath: boolean, roll: number): number
	local base = if suddenDeath
		then config.MinFuseSeconds
		else math.max(config.MinFuseSeconds, config.StartFuseSeconds - config.FuseShrinkPerCycle * (cycle - 1))
	return base + (roll * 2 - 1) * config.FuseJitterSeconds
end

function HotPotatoRules.potatoCount(config: Config, mode: Mode, aliveCount: number, suddenDeath: boolean): number
	if mode == "Elimination" and not suddenDeath and aliveCount >= config.SecondPotatoAtPlayers then
		return 2
	end
	return 1
end

function HotPotatoRules.new<P>(players: { P }, now: number, config: Config): State<P>
	local scores = {}
	for _, player in players do
		scores[player] = 0
	end
	return {
		config = config,
		players = table.clone(players),
		mode = if #players == 2 then "BestOf3" else "Elimination",
		startedAt = now,
		out = {},
		left = {},
		outTimes = {},
		center = nil,
		outOfBoundsSince = {},
		cycle = 0,
		suddenDeath = false,
		capped = false,
		decided = false,
		potatoes = {},
		nextDealAt = now + config.FirstDealSeconds,
		scores = scores,
	}
end

function HotPotatoRules.isAlive<P>(state: State<P>, player: P): boolean
	return table.find(state.players, player) ~= nil and not state.out[player]
end

function HotPotatoRules.alive<P>(state: State<P>): { P }
	local alive = {}
	for _, player in state.players do
		if not state.out[player] then
			table.insert(alive, player)
		end
	end
	return alive
end

function HotPotatoRules.holder<P>(state: State<P>, slot: number): P?
	local potato = state.potatoes[slot]
	return potato and potato.holder
end

function HotPotatoRules.isDecided<P>(state: State<P>): boolean
	return state.decided
end

local function isHolder<P>(state: State<P>, player: P): boolean
	for slot = 1, SLOTS do
		local potato = state.potatoes[slot]
		if potato and potato.holder == player then
			return true
		end
	end
	return false
end

local function hasPotato<P>(state: State<P>): boolean
	return state.potatoes[1] ~= nil or state.potatoes[2] ~= nil
end

local function pick<P>(list: { P }, roll: number): P
	return list[math.clamp(math.floor(roll * #list) + 1, 1, #list)]
end

-- Gives `slot` a new potato: a random alive player who holds none, and a fresh fuse for the current cycle.
local function give<P>(state: State<P>, slot: number, now: number, random: () -> number, events: { Event<P> })
	local candidates = {}
	for _, player in HotPotatoRules.alive(state) do
		if not isHolder(state, player) then
			table.insert(candidates, player)
		end
	end
	if #candidates == 0 then
		state.potatoes[slot] = nil
		return
	end
	local holder = pick(candidates, random())
	local fuse = HotPotatoRules.fuseFor(state.config, state.cycle, state.suddenDeath, random())
	state.potatoes[slot] = {
		holder = holder,
		explodesAt = now + fuse,
		canPassAt = now + state.config.PassCooldownSeconds, -- a new holder holds it briefly, dealt or passed
		giver = nil,
		noPassBackUntil = now,
	}
	table.insert(events, { kind = "Dealt", slot = slot, holder = holder })
end

local function knockOut<P>(state: State<P>, player: P, now: number)
	state.out[player] = true
	table.insert(state.outTimes, { player = player, at = now })
end

-- The other player in a best-of-3 round.
local function opponent<P>(state: State<P>, player: P): P?
	for _, other in state.players do
		if other ~= player then
			return other
		end
	end
	return nil
end

local function explode<P>(state: State<P>, slot: number, now: number, events: { Event<P> })
	local potato = state.potatoes[slot] :: Potato<P>
	state.potatoes[slot] = nil
	if state.mode == "BestOf3" then
		local scorer = opponent(state, potato.holder)
		if scorer ~= nil then
			state.scores[scorer] += 1
		end
		table.insert(events, {
			kind = "Exploded",
			slot = slot,
			holder = potato.holder,
			eliminated = false,
			scoredBy = scorer,
		})
	else
		knockOut(state, potato.holder, now)
		table.insert(events, { kind = "Exploded", slot = slot, holder = potato.holder, eliminated = true })
	end
end

local function scoresTied<P>(state: State<P>): boolean
	local a, b = state.players[1], state.players[2]
	return state.scores[a] == state.scores[b]
end

-- Whether the round is over, given who is alive, the scores and the cap.
local function checkDecided<P>(state: State<P>): boolean
	local aliveCount = #HotPotatoRules.alive(state)
	if state.mode == "BestOf3" then
		if aliveCount < 2 then
			return true
		end
		for _, score in state.scores do
			if score >= state.config.WinPoints then
				return true
			end
		end
		return (state.capped or state.suddenDeath) and not scoresTied(state) and not hasPotato(state)
	end
	if aliveCount == 0 then
		return true
	end
	return state.capped or (aliveCount < 2 and #state.players >= 2)
end

local function decide<P>(state: State<P>, events: { Event<P> })
	state.decided = true
	state.potatoes = {}
	state.nextDealAt = nil
	table.insert(events, { kind = "Decided" })
end

local function gap<P>(state: State<P>): number
	return if state.mode == "BestOf3" then state.config.BestOf3GapSeconds else state.config.CycleGapSeconds
end

-- After explosions or a player leaving: end the round, or schedule the next cycle once every potato is gone.
local function afterChange<P>(state: State<P>, now: number, events: { Event<P> })
	if checkDecided(state) then
		decide(state, events)
		return
	end
	if state.capped and state.mode == "BestOf3" and not state.suddenDeath and not hasPotato(state) then
		state.suddenDeath = true
		state.nextDealAt = now + gap(state)
		return
	end
	if not hasPotato(state) and state.nextDealAt == nil then
		state.nextDealAt = now + gap(state)
	end
end

-- Sets the center from the first positions seen, then times how long each alive player has been out of bounds.
-- A player with no position is in bounds (dead or respawning), unless `hidden`.
local function trackBounds<P>(state: State<P>, now: number, positions: { [P]: Vector3 }, hidden: { [P]: boolean })
	local center = state.center
	if not center then
		local sum, count = Vector3.zero, 0
		for _, position in positions do
			sum += position
			count += 1
		end
		if count == 0 then
			return
		end
		center = sum / count
		state.center = center
	end
	for _, player in HotPotatoRules.alive(state) do
		local at = positions[player]
		local offset = if at then at - (center :: Vector3) else Vector3.zero
		local outside = hidden[player] == true
			or Vector3.new(offset.X, 0, offset.Z).Magnitude > state.config.OutOfBoundsRadius
			or math.abs(offset.Y) > state.config.OutOfBoundsHeight
		if not outside then
			state.outOfBoundsSince[player] = nil
		elseif state.outOfBoundsSince[player] == nil then
			state.outOfBoundsSince[player] = now
		end
	end
end

local function outOfBoundsLongEnough<P>(state: State<P>, player: P, now: number): boolean
	local since = state.outOfBoundsSince[player]
	return since ~= nil and now - since >= state.config.OutOfBoundsSeconds
end

local function tryPass<P>(state: State<P>, slot: number, now: number, positions: { [P]: Vector3 }, events: { Event<P> })
	local potato = state.potatoes[slot]
	if not potato or now < potato.canPassAt then
		return
	end
	local from = positions[potato.holder]
	if not from then
		return
	end
	local best: P? = nil
	local bestDistance = state.config.PassRange
	for _, player in HotPotatoRules.alive(state) do
		local at = positions[player]
		local blocked = player == potato.giver and now < potato.noPassBackUntil
		if not blocked and not isHolder(state, player) then
			local distance = if at then (at - from).Magnitude else math.huge
			if distance > state.config.PassRange and outOfBoundsLongEnough(state, player, now) then
				distance = state.config.PassRange -- in range, but behind anyone really in range
			end
			if distance <= bestDistance then
				best, bestDistance = player, distance
			end
		end
	end
	if best == nil then
		return
	end
	local giver = potato.holder
	potato.holder = best
	potato.giver = giver
	potato.canPassAt = now + state.config.PassCooldownSeconds
	potato.noPassBackUntil = now + state.config.NoPassBackSeconds
	table.insert(events, { kind = "Passed", slot = slot, from = giver, to = best })
end

-- Advances the round to `now`. `positions` holds each player's character position (missing: no character).
-- `random` returns a number from 0 to 1. `hidden` marks players with a living character but no position.
-- Returns what happened, in order.
function HotPotatoRules.step<P>(
	state: State<P>,
	now: number,
	positions: { [P]: Vector3 },
	random: () -> number,
	hidden: { [P]: boolean }?
): { Event<P> }
	local events: { Event<P> } = {}
	if state.decided then
		return events
	end

	local changed = false
	for slot = 1, SLOTS do
		local potato = state.potatoes[slot]
		if potato and now >= potato.explodesAt then
			explode(state, slot, now, events)
			changed = true
		end
	end
	if not state.capped and now - state.startedAt >= state.config.CapSeconds then
		state.capped = true
		for slot = 1, SLOTS do
			if state.potatoes[slot] then
				explode(state, slot, now, events)
			end
		end
		changed = true
	end
	if changed then
		afterChange(state, now, events)
		if state.decided then
			return events
		end
	end

	trackBounds(state, now, positions, hidden or {})
	for slot = 1, SLOTS do
		tryPass(state, slot, now, positions, events)
	end

	local dealAt = state.nextDealAt
	if dealAt and now >= dealAt and not hasPotato(state) then
		state.nextDealAt = nil
		state.cycle += 1
		local count =
			HotPotatoRules.potatoCount(state.config, state.mode, #HotPotatoRules.alive(state), state.suddenDeath)
		for slot = 1, count do
			give(state, slot, now, random, events)
		end
	end
	return events
end

-- A player left (`reason` "Left") or was knocked out some other way. A potato they held goes to another alive
-- player with a fresh fuse, in the same cycle. Players who left get no placement.
function HotPotatoRules.removePlayer<P>(
	state: State<P>,
	player: P,
	reason: string,
	now: number,
	random: () -> number
): { Event<P> }
	local events: { Event<P> } = {}
	if not HotPotatoRules.isAlive(state, player) then
		return events
	end
	if reason == "Left" then
		state.out[player] = true
		state.left[player] = true
	else
		knockOut(state, player, now)
	end
	if state.decided then
		return events
	end
	if checkDecided(state) then
		decide(state, events)
		return events
	end
	for slot = 1, SLOTS do
		local potato = state.potatoes[slot]
		if potato and potato.holder == player then
			give(state, slot, now, random, events)
		end
	end
	afterChange(state, now, events)
	return events
end

-- Each player's place (1 = first), for everyone who didn't leave.
function HotPotatoRules.placements<P>(state: State<P>): { [P]: number }
	local places: { [P]: number } = {}
	if state.mode == "BestOf3" then
		local alive = HotPotatoRules.alive(state)
		if #alive == 0 then
			return places
		elseif #alive == 1 then
			places[alive[1]] = 1
			for _, player in state.players do
				if player ~= alive[1] and not state.left[player] then
					places[player] = 2
				end
			end
			return places
		end
		local a, b = state.players[1], state.players[2]
		local scoreA, scoreB = state.scores[a], state.scores[b]
		places[a] = if scoreA >= scoreB then 1 else 2
		places[b] = if scoreB >= scoreA then 1 else 2
		return places
	end

	local ranked = 0
	for _, player in HotPotatoRules.alive(state) do
		places[player] = 1
		ranked += 1
	end
	local i = #state.outTimes
	while i >= 1 do
		local at = state.outTimes[i].at
		local place = ranked + 1
		while i >= 1 and state.outTimes[i].at == at do
			places[state.outTimes[i].player] = place
			ranked += 1
			i -= 1
		end
	end
	return places
end

return HotPotatoRules
