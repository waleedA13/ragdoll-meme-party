--!strict
-- Logs each player's first session as Roblox onboarding funnel steps (#86), shown in Creator Hub under
-- Analytics > Funnels > Onboarding. The steps and the order rule are in OnboardingSteps:
--   1 Joined                 PlayerAdded
--   2 First round started    PhaseChanged("Playing") with the player in the round (RoundStatus set)
--   3 First shove            ShoveService.Shoved (a shove the server accepted, hit or whiff)
--   4 First ragdoll          the character's Ragdolled attribute turns true (set only by RagdollService)
--   5 First round finished   PhaseChanged("Results") for a player who was in that round, placed or knocked out
--   6 Second round started   the second Playing they're in
-- Everything comes from server state: nothing from the client is read. The work runs on joins, leaves, phase
-- changes and accepted shoves, never per frame. A player's Ragdolled listener is dropped once step 4 is reached.
-- Logging goes through `logStep` (AnalyticsService:LogOnboardingFunnelStepEvent in the game, which only logs in
-- published games). A logging error is warned about once and never reaches gameplay; that step isn't retried.
-- A player who left is never logged, and their state goes on PlayerRemoving.
-- Spec: tests/integration/OnboardingService.spec.luau (rules: tests/unit/shared/Onboarding/)

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OnboardingSteps = require(ReplicatedStorage.Shared.Onboarding.OnboardingSteps)

export type Deps = {
	-- Defaults: AnalyticsService, "in the round" = the server-set RoundStatus attribute (EliminationService sets
	-- it for every round player before PhaseChanged("Playing") fires), "in the game" = parented to Players.
	logStep: ((player: Player, step: number, name: string) -> ())?,
	isInRound: ((player: Player) -> boolean)?,
	isInGame: ((player: Player) -> boolean)?,
}

type PlayerState = {
	progress: OnboardingSteps.Progress,
	roundsStarted: number,
	inRound: boolean, -- in the round that's playing now
	characterAdded: RBXScriptConnection?,
	ragdolled: RBXScriptConnection?, -- the current character's Ragdolled listener
}

local OnboardingService = {}
OnboardingService.__index = OnboardingService

export type OnboardingService = typeof(setmetatable(
	{} :: {
		_deps: Deps,
		_states: { [Player]: PlayerState },
		_warned: boolean,
	},
	OnboardingService
))

local function logToAnalytics(player: Player, step: number, name: string)
	AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
end

local function hasRoundStatus(player: Player): boolean
	return player:GetAttribute("RoundStatus") ~= nil
end

local function isInGame(player: Player): boolean
	return player.Parent == Players
end

function OnboardingService.new(deps: Deps): OnboardingService
	return setmetatable({ _deps = deps, _states = {}, _warned = false }, OnboardingService)
end

local function disconnectAll(state: PlayerState)
	if state.characterAdded then
		state.characterAdded:Disconnect()
		state.characterAdded = nil
	end
	if state.ragdolled then
		state.ragdolled:Disconnect()
		state.ragdolled = nil
	end
end

-- Marks the step reached and logs whatever it lets through. Logging can't yield or throw into the caller.
local function reach(self: OnboardingService, player: Player, id: OnboardingSteps.StepId)
	local state = self._states[player]
	if not state then
		return
	end
	local inGame: (Player) -> boolean = self._deps.isInGame or isInGame
	local log: (Player, number, string) -> () = self._deps.logStep or logToAnalytics
	for _, entry in OnboardingSteps.reach(state.progress, id) do
		if not inGame(player) then
			return
		end
		local ok, err = pcall(function()
			log(player, entry.step, entry.name)
		end)
		if not ok and not self._warned then
			self._warned = true
			warn(`[OnboardingService] logging a funnel step failed (further failures are not shown): {err}`)
		end
	end
end

-- Players.PlayerAdded: step 1. A player already added is ignored.
function OnboardingService.playerAdded(self: OnboardingService, player: Player)
	if self._states[player] then
		return
	end
	self._states[player] = {
		progress = OnboardingSteps.new(),
		roundsStarted = 0,
		inRound = false,
	}
	reach(self, player, "Joined")
end

-- Players.PlayerRemoving: drops the player's state and listeners, so nothing is logged for them again.
function OnboardingService.playerRemoving(self: OnboardingService, player: Player)
	local state = self._states[player]
	if state then
		disconnectAll(state)
		self._states[player] = nil
	end
end

-- RoundService.PhaseChanged handler.
function OnboardingService.onPhaseChanged(self: OnboardingService, phase: string)
	local inRound: (Player) -> boolean = self._deps.isInRound or hasRoundStatus
	for player, state in self._states do
		if phase == "Playing" then
			state.inRound = inRound(player)
			if state.inRound and state.roundsStarted < 2 then
				state.roundsStarted += 1
				reach(self, player, if state.roundsStarted == 1 then "FirstRoundStarted" else "SecondRoundStarted")
			end
		elseif state.inRound then
			-- Results: the round they were in is over, whether they placed or were knocked out.
			state.inRound = false
			if phase == "Results" then
				reach(self, player, "FirstRoundFinished")
			end
		end
	end
end

-- ShoveService.Shoved handler (fires only for shoves the server accepted).
function OnboardingService.onShove(self: OnboardingService, player: Player)
	reach(self, player, "FirstShove")
end

function OnboardingService.onRagdolled(self: OnboardingService, player: Player)
	reach(self, player, "FirstRagdoll")
	local state = self._states[player]
	if state then
		disconnectAll(state) -- step 4 is reached: nothing left to listen to
	end
end

-- Listens to `character`'s Ragdolled attribute until step 4 is reached, replacing the last character's listener.
function OnboardingService.watchCharacter(self: OnboardingService, player: Player, character: Model)
	local state = self._states[player]
	if not state or OnboardingSteps.hasReached(state.progress, "FirstRagdoll") then
		return
	end
	if character:GetAttribute("Ragdolled") == true then
		self:onRagdolled(player)
		return
	end
	if state.ragdolled then
		state.ragdolled:Disconnect()
	end
	state.ragdolled = character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		if character:GetAttribute("Ragdolled") == true then
			self:onRagdolled(player)
		end
	end)
end

-- How many listeners are connected, for specs to catch leaks.
function OnboardingService.listenerCount(self: OnboardingService): number
	local n = 0
	for _, state in self._states do
		n += (if state.characterAdded then 1 else 0) + (if state.ragdolled then 1 else 0)
	end
	return n
end

-- How many players the service holds state for, for specs to catch leaks.
function OnboardingService.trackedCount(self: OnboardingService): number
	local n = 0
	for _ in self._states do
		n += 1
	end
	return n
end

-- Wires the real Players: joins, leaves and each character's Ragdolled attribute.
function OnboardingService.start(self: OnboardingService)
	local function added(player: Player)
		self:playerAdded(player)
		local state = self._states[player]
		if not state or state.characterAdded then
			return -- PlayerAdded can also fire for a player the GetPlayers loop below already added
		end
		state.characterAdded = player.CharacterAdded:Connect(function(character)
			self:watchCharacter(player, character)
		end)
		if player.Character then
			self:watchCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(function(player)
		self:playerRemoving(player)
	end)
	for _, player in Players:GetPlayers() do
		added(player)
	end
end

return OnboardingService
