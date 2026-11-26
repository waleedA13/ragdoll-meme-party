--!strict
-- Runs the round loop on the server: connects RoundStateMachine to the real clock and player count.
-- The current phase is published as attributes on `stateFolder` (ReplicatedStorage.RoundState in the game):
--   Phase: "Lobby" | "Voting" | "Playing" | "Results"
--   PhaseEndsAt: server time (workspace:GetServerTimeNow()) when the phase ends
-- Attributes replicate to clients by themselves, including to players who join late. No RemoteEvents.
-- Other server systems listen to `service.PhaseChanged.Event` (fires once per change, with the new phase).
-- Spec: tests/integration/RoundService.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoundStateMachine = require(ReplicatedStorage.Shared.Round.RoundStateMachine)

export type Deps = {
	config: RoundStateMachine.RoundConfig,
	now: () -> number,
	getPlayerCount: () -> number,
	stateFolder: Folder,
}

local RoundService = {}
RoundService.__index = RoundService

export type RoundService = typeof(setmetatable(
	{} :: {
		PhaseChanged: BindableEvent,
		_deps: Deps,
		_state: RoundStateMachine.State,
	},
	RoundService
))

local function publish(self: RoundService)
	local folder = self._deps.stateFolder
	folder:SetAttribute("Phase", self._state.phase)
	folder:SetAttribute("PhaseEndsAt", self._deps.now() + self._state.timeLeft)
end

function RoundService.new(deps: Deps): RoundService
	local self = setmetatable({
		PhaseChanged = Instance.new("BindableEvent"),
		_deps = deps,
		_state = RoundStateMachine.new(deps.config),
	}, RoundService)
	publish(self)
	return self
end

-- Advances the round by `dt` seconds. Call once per frame.
function RoundService.step(self: RoundService, dt: number)
	local before = self._state
	local after = RoundStateMachine.tick(before, self._deps.config, dt, self._deps.getPlayerCount())
	self._state = after

	if after.phase ~= before.phase then
		publish(self)
		self.PhaseChanged:Fire(after.phase)
	elseif after.timeLeft > before.timeLeft - dt + 1e-6 then
		-- Same phase but the timer restarted (lobby waiting for players): only the end time moves.
		publish(self)
	end
end

function RoundService.getPhase(self: RoundService): RoundStateMachine.Phase
	return self._state.phase
end

return RoundService
