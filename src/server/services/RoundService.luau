--!strict
-- Runs the round loop on the server: connects RoundStateMachine to the real clock and player count.
-- The current phase is published as attributes on `stateFolder` (ReplicatedStorage.RoundState in the game):
--   Phase: "Lobby" | "Voting" | "Playing" | "Results"
--   PhaseEndsAt: server time (workspace:GetServerTimeNow()) when the phase ends
--   WaitingForPlayers: true while the Lobby has fewer than MinPlayers players (its timer just restarts then),
--     false otherwise. Recomputed every step, so it flips as soon as someone joins or leaves.
--   MinPlayers: players needed to leave the Lobby (config.MinPlayers), set once
--   EndReason: why the last round ended, set before Phase becomes Results: "TimeUp" for a timed end, or the
--     reason given to endRoundEarly ("LastStanding"), which must be 1 to 20 letters or it's published as "Ended".
--     Cleared (nil) before Phase becomes Playing, so a late joiner never sees the last round's reason.
-- Attributes replicate to clients by themselves, including to players who join late. No RemoteEvents.
-- `rounds` in Deps is the list to pick from. When Voting ends, one round is picked from those whose definition's
-- minPlayers fits the player count at that moment (a round without a definition needs 1); if none fits, the one
-- with the lowest minPlayers runs (RoundPicker). Rounds whose `getArena()` is nil then are left out; if no round
-- has an arena, none runs and RoundId and ThemeId are cleared. The pick is `pickRound(eligible, playerCount)` if
-- given (an error or a round not in `eligible` is warned about and falls back to random), else uniformly random
-- through `random` (math.random by default). The picked round starts when Playing begins and stops when Results
-- begins.
-- With `resetEliminations` too (EliminationService.reset in the game), it's called with the round's players
-- just before `start` and with {} just after `stop`, so `stop` can still read the elimination order.
-- Its results stay readable with `service:getLastResults()` until the next round starts.
-- `service:endRoundEarly(reason)` ends Playing before its timer, exactly like a timed end (see below). With
-- `onLastStanding` in the setup (EliminationService.onLastStanding), RoundService registers a callback that
-- ends the round when 1 or 0 players are left; a round that wants its own handling registers over it in `start`.
-- Other server systems listen to `service.PhaseChanged.Event` (fires once per change, with the new phase).
-- The picked round's definition (RoundDefinitions.luau, matched by the round's `name`) sets how long that Playing
-- lasts, falling back to `config.RoundSeconds`. Its ids are published as attributes, before Phase becomes Playing:
--   RoundId: the picked round's id (its `name`), ThemeId: its theme's id (nil without a definition)
-- Both are nil until the first pick and then keep the last picked round's ids through Results and Lobby.
-- Definitions are loaded once, in `new`: a bad one errors in Studio and is skipped with a warning in live.
-- Spec: tests/integration/RoundService.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunService = game:GetService("RunService")

local RoundDefinition = require(ReplicatedStorage.Shared.Round.RoundDefinition)
local RoundDefinitions = require(ReplicatedStorage.Shared.Round.RoundDefinitions)
local RoundPicker = require(ReplicatedStorage.Shared.Round.RoundPicker)
local EndReason = require(ReplicatedStorage.Shared.Round.EndReason)
local RoundStateMachine = require(ReplicatedStorage.Shared.Round.RoundStateMachine)
local Types = require(ReplicatedStorage.Shared.Types)

-- The round to run in the Playing phase, where its arena is and who plays it.
export type RoundSetup = {
	round: Types.Round,
	getArena: () -> Instance?,
	getPlayers: () -> { Player },
	resetEliminations: ((players: { Player }) -> ())?,
	onLastStanding: ((callback: ({ Player }) -> ()) -> ())?,
}

export type Deps = {
	config: RoundStateMachine.RoundConfig,
	now: () -> number,
	getPlayerCount: () -> number,
	stateFolder: Folder,
	rounds: { RoundSetup },
	-- Picks from the rounds that fit (never empty). Default: uniformly random through `random`, a number in [0, 1).
	pickRound: ((eligible: { RoundSetup }, playerCount: number) -> RoundSetup)?,
	random: (() -> number)?,
	-- Defaults: the game's RoundDefinitions, and failing loudly only in Studio.
	definitions: { any }?,
	failLoudly: boolean?,
}

local RoundService = {}
RoundService.__index = RoundService

export type RoundService = typeof(setmetatable(
	{} :: {
		PhaseChanged: BindableEvent,
		_deps: Deps,
		_config: RoundStateMachine.RoundConfig,
		_state: RoundStateMachine.State,
		_definitions: { [string]: Types.RoundDefinition },
		-- The round picked at the end of the last Voting phase.
		_picked: RoundSetup?,
		_running: RoundSetup?,
		_lastResults: Types.RoundResults?,
		_waiting: boolean?,
		-- How many players the running round started with (nil when no round is running).
		_roundPlayerCount: number?,
		-- True while the round's `start` runs; an early end asked for then waits until it returns.
		_starting: boolean?,
		_endRequested: string?,
	},
	RoundService
))

local function publish(self: RoundService)
	local folder = self._deps.stateFolder
	folder:SetAttribute("Phase", self._state.phase)
	folder:SetAttribute("PhaseEndsAt", self._deps.now() + self._state.timeLeft)
end

-- Sets WaitingForPlayers only when it changes, so it doesn't replicate every frame.
local function publishWaiting(self: RoundService)
	local waiting = self._state.phase == "Lobby" and self._deps.getPlayerCount() < self._config.MinPlayers
	if waiting ~= self._waiting then
		self._waiting = waiting
		self._deps.stateFolder:SetAttribute("WaitingForPlayers", waiting)
	end
end

local function loadDefinitions(deps: Deps): { [string]: Types.RoundDefinition }
	local failLoudly = if deps.failLoudly == nil then RunService:IsStudio() else deps.failLoudly
	local byId, problems = RoundDefinition.loadAll(deps.definitions or RoundDefinitions, failLoudly)
	for _, problem in problems do
		warn(`[RoundService] skipping {problem}`)
	end
	return byId
end

function RoundService.new(deps: Deps): RoundService
	-- A copy: RoundSeconds changes with every pick, the rest stays the config's.
	local config = table.clone(deps.config)
	local self = setmetatable({
		PhaseChanged = Instance.new("BindableEvent"),
		_deps = deps,
		_config = config,
		_state = RoundStateMachine.new(config),
		_definitions = loadDefinitions(deps),
	}, RoundService)
	deps.stateFolder:SetAttribute("MinPlayers", config.MinPlayers)
	publish(self)
	publishWaiting(self)
	return self
end

-- Like a round's start and stop, an error here is only warned about, so the phases keep moving.
local function resetEliminations(setup: RoundSetup, players: { Player })
	if setup.resetEliminations then
		xpcall(setup.resetEliminations, function(err)
			warn(`[RoundService] resetting eliminations failed: {err}`)
		end, players)
	end
end

-- Picks the next round with the player count right now, then sets the Playing length and the ids from its
-- definition. Rounds without an arena are left out; with none left, nothing runs and both ids are cleared.
local function pickRound(self: RoundService)
	local deps = self._deps
	local playerCount = deps.getPlayerCount()
	local withArena: { RoundSetup } = {}
	for _, setup in deps.rounds do
		if setup.getArena() then
			table.insert(withArena, setup)
		end
	end
	local eligible = RoundPicker.eligible(withArena, function(setup: RoundSetup): number
		local def = self._definitions[setup.round.name]
		return if def then def.minPlayers else 1
	end, playerCount)
	if #eligible == 0 then
		if #deps.rounds > 0 then
			warn("[RoundService] no round has an arena, so none runs")
		end
		self._picked = nil
		self._config.RoundSeconds = deps.config.RoundSeconds
		deps.stateFolder:SetAttribute("RoundId", nil)
		deps.stateFolder:SetAttribute("ThemeId", nil)
		return
	end
	local picked: RoundSetup? = nil
	if deps.pickRound then
		-- Like a round's start and stop, a broken pick must not stop the phases: fall back to random.
		local ok, result = pcall(deps.pickRound, eligible, playerCount)
		if ok and table.find(eligible, result) then
			picked = result
		else
			warn(
				`[RoundService] pickRound failed ({if ok then "not an eligible round" else result}), picking at random`
			)
		end
	end
	picked = picked or RoundPicker.pickRandom(eligible, deps.random or math.random)
	assert(picked, "eligible is never empty here")
	local def = self._definitions[picked.round.name]
	self._picked = picked
	self._config.RoundSeconds = RoundDefinition.durationOf(def, deps.config.RoundSeconds)
	deps.stateFolder:SetAttribute("RoundId", picked.round.name)
	deps.stateFolder:SetAttribute("ThemeId", def and def.theme.id)
end

-- Starts the picked round when Playing begins and stops it when Results begins.
local function runRound(self: RoundService, phase: RoundStateMachine.Phase)
	if phase == "Playing" then
		local setup = self._picked
		if not setup then
			return
		end
		local arena = setup.getArena()
		if not arena then
			warn(`[RoundService] no arena for round {setup.round.name}, skipping it`)
			return
		end
		self._lastResults = nil
		self._running = setup
		local players = setup.getPlayers()
		self._roundPlayerCount = #players
		resetEliminations(setup, players)
		-- After the reset (which clears the callback) and before start (so the round can replace it).
		if setup.onLastStanding then
			setup.onLastStanding(function()
				self:endRoundEarly("LastStanding")
			end)
		end
		self._starting = true
		xpcall(setup.round.start, function(err)
			warn(`[RoundService] round {setup.round.name} failed to start: {err}`)
		end, arena, players)
		self._starting = nil
	elseif self._running then
		local setup = self._running
		local round = setup.round
		self._running = nil
		self._roundPlayerCount = nil
		-- A broken round must not stop the phases: the error is reported and the round has no results.
		local ok, results = pcall(round.stop)
		if ok then
			self._lastResults = results
		else
			warn(`[RoundService] round {round.name} failed to stop: {results}`)
		end
		resetEliminations(setup, {})
	end
end

-- Moves to a new phase: publishes it, starts or stops the round, then fires PhaseChanged once.
-- `endReason` is why Playing ended early (already sanitized); a move to Results without one is a timed end.
local function enter(self: RoundService, state: RoundStateMachine.State, endReason: string?)
	if state.phase == "Playing" then
		-- Voting just ended: pick now, and run Playing for the picked round's length.
		pickRound(self)
		state = { phase = state.phase, timeLeft = self._config.RoundSeconds }
	end
	self._state = state
	-- Before Phase, so a client reacting to Phase already reads the new value.
	if state.phase == "Results" then
		self._deps.stateFolder:SetAttribute("EndReason", endReason or EndReason.TimeUp)
	elseif state.phase == "Playing" then
		self._deps.stateFolder:SetAttribute("EndReason", nil)
	end
	publish(self)
	runRound(self, state.phase)
	self.PhaseChanged:Fire(state.phase)
	-- The round asked to end during its own start: end it now, after Playing has been announced.
	local reason = self._endRequested
	if reason then
		self._endRequested = nil
		self:endRoundEarly(reason)
	end
end

-- Advances the round by `dt` seconds. Call once per frame.
function RoundService.step(self: RoundService, dt: number)
	local before = self._state
	local after = RoundStateMachine.tick(before, self._config, dt, self._deps.getPlayerCount())

	if after.phase ~= before.phase then
		enter(self, after)
	else
		self._state = after
		if after.timeLeft > before.timeLeft - dt + 1e-6 then
			-- Same phase but the timer restarted (lobby waiting for players): only the end time moves.
			publish(self)
		end
	end
	publishWaiting(self)
end

-- Ends Playing now and moves to Results, the same as a timed end: the round stops, Phase and PhaseEndsAt are
-- published and PhaseChanged fires once. Returns true if the round ends (or will, once its `start` returns).
-- Does nothing and returns false outside Playing, when already ending, or when the round started with fewer
-- than 2 players (so a solo round isn't over the moment it begins). Safe to call from the round's own
-- start or stop and from a PhaseChanged handler.
function RoundService.endRoundEarly(self: RoundService, reason: string): boolean
	-- First, so a nil or junk reason from untyped code is "Ended" (and a nil one can't lose a deferred end).
	reason = EndReason.sanitize(reason)
	if self._state.phase ~= "Playing" or self._endRequested then
		return false
	end
	if self._roundPlayerCount and self._roundPlayerCount < 2 then
		return false
	end
	if self._starting then
		self._endRequested = reason
		return true
	end
	print(`[RoundService] ending the round early: {reason}`)
	enter(self, RoundStateMachine.endPlaying(self._state, self._config), reason)
	return true
end

function RoundService.getPhase(self: RoundService): RoundStateMachine.Phase
	return self._state.phase
end

-- Results of the last round that finished, kept until the next round starts. Nil if none ran.
function RoundService.getLastResults(self: RoundService): Types.RoundResults?
	return self._lastResults
end

return RoundService
