--!strict
-- Runs the round loop on the server: connects RoundStateMachine to the real clock and player count.
-- The current phase is published as attributes on `stateFolder` (ReplicatedStorage.RoundState in the game):
--   Phase: "Lobby" | "Voting" | "Playing" | "Results"
--   PhaseEndsAt: server time (workspace:GetServerTimeNow()) when the phase ends
--   WaitingForPlayers: true while the Lobby has fewer than MinPlayers players (its timer just restarts then),
--     false otherwise. Recomputed every step, so it flips as soon as someone joins or leaves.
--   MinPlayers: players needed to leave the Lobby (config.MinPlayers), set once
-- Attributes replicate to clients by themselves, including to players who join late. No RemoteEvents.
-- With a `round` in Deps, the round starts when Playing begins and stops when Results begins.
-- With `resetEliminations` too (EliminationService.reset in the game), it's called with the round's players
-- just before `start` and with {} just after `stop`, so `stop` can still read the elimination order.
-- Its results stay readable with `service:getLastResults()` until the next round starts.
-- Other server systems listen to `service.PhaseChanged.Event` (fires once per change, with the new phase).
-- The round's definition (RoundDefinitions.luau, matched by the round's `name`) sets how long Playing lasts,
-- falling back to `config.RoundSeconds`. Its ids are published as attributes too:
--   RoundId: the active round's id (its `name`), ThemeId: its theme's id (nil without a definition)
-- Definitions are checked on load: a bad one errors in Studio and is skipped with a warning in live.
-- Spec: tests/integration/RoundService.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunService = game:GetService("RunService")

local RoundDefinition = require(ReplicatedStorage.Shared.Round.RoundDefinition)
local RoundDefinitions = require(ReplicatedStorage.Shared.Round.RoundDefinitions)
local RoundStateMachine = require(ReplicatedStorage.Shared.Round.RoundStateMachine)
local Types = require(ReplicatedStorage.Shared.Types)

-- The round to run in the Playing phase, where its arena is and who plays it.
export type RoundSetup = {
	round: Types.Round,
	getArena: () -> Instance?,
	getPlayers: () -> { Player },
	resetEliminations: ((players: { Player }) -> ())?,
}

export type Deps = {
	config: RoundStateMachine.RoundConfig,
	now: () -> number,
	getPlayerCount: () -> number,
	stateFolder: Folder,
	round: RoundSetup?,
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
		_running: Types.Round?,
		_lastResults: Types.RoundResults?,
		_waiting: boolean?,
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

-- The phase timings for the active round: `config` with RoundSeconds from the round's definition.
local function activeConfig(deps: Deps): (RoundStateMachine.RoundConfig, Types.RoundDefinition?)
	local failLoudly = if deps.failLoudly == nil then RunService:IsStudio() else deps.failLoudly
	local byId, problems = RoundDefinition.loadAll(deps.definitions or RoundDefinitions, failLoudly)
	for _, problem in problems do
		warn(`[RoundService] skipping {problem}`)
	end
	local def = deps.round and byId[deps.round.round.name]
	local config = table.clone(deps.config)
	config.RoundSeconds = RoundDefinition.durationOf(def, deps.config.RoundSeconds)
	return config, def
end

function RoundService.new(deps: Deps): RoundService
	local config, def = activeConfig(deps)
	local self = setmetatable({
		PhaseChanged = Instance.new("BindableEvent"),
		_deps = deps,
		_config = config,
		_state = RoundStateMachine.new(config),
	}, RoundService)
	if deps.round then
		deps.stateFolder:SetAttribute("RoundId", deps.round.round.name)
		deps.stateFolder:SetAttribute("ThemeId", def and def.theme.id)
	end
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

-- Starts the round when Playing begins and stops it when Results begins.
local function runRound(self: RoundService, phase: RoundStateMachine.Phase)
	local setup = self._deps.round
	if not setup then
		return
	end
	if phase == "Playing" then
		local arena = setup.getArena()
		if not arena then
			warn(`[RoundService] no arena for round {setup.round.name}, skipping it`)
			return
		end
		self._lastResults = nil
		self._running = setup.round
		local players = setup.getPlayers()
		resetEliminations(setup, players)
		xpcall(setup.round.start, function(err)
			warn(`[RoundService] round {setup.round.name} failed to start: {err}`)
		end, arena, players)
	elseif self._running then
		local round = self._running
		self._running = nil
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

-- Advances the round by `dt` seconds. Call once per frame.
function RoundService.step(self: RoundService, dt: number)
	local before = self._state
	local after = RoundStateMachine.tick(before, self._config, dt, self._deps.getPlayerCount())
	self._state = after

	if after.phase ~= before.phase then
		publish(self)
		runRound(self, after.phase)
		self.PhaseChanged:Fire(after.phase)
	elseif after.timeLeft > before.timeLeft - dt + 1e-6 then
		-- Same phase but the timer restarted (lobby waiting for players): only the end time moves.
		publish(self)
	end
	publishWaiting(self)
end

function RoundService.getPhase(self: RoundService): RoundStateMachine.Phase
	return self._state.phase
end

-- Results of the last round that finished, kept until the next round starts. Nil if none ran.
function RoundService.getLastResults(self: RoundService): Types.RoundResults?
	return self._lastResults
end

return RoundService
