-- Adapted from third_party/rmp-kit/code/tutorial/src/RmpTutorial.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The first-minute tutorial's server part (#163). It owns every player's progress (TutorialProgress) and
-- completes steps from what the round already knows:
--   RoundStarted: Playing begins with the player's RoundStatus "Alive" (EliminationService put them in the round).
--   Shoved: ShoveService carried out a shove ("Hit" or "Whiff") for a player alive in a round that is Playing.
--   Ragdolled: the server sets the character's "Ragdolled" attribute while the player is in a Playing round.
--   RoundEnded: Results begins for a player who was in the round when it started.
-- Clients only send "skip" and "hint" (Remotes.Tutorial), rate limited and checked here; neither grants anything.
-- State reaches the client as JSON in the `Tutorial` player attribute (attributes a client sets don't replicate).
-- Funnel: the tutorial's own versioned funnel (Config.Tutorial.FunnelName) through the `funnel` dep.
-- It is not the onboarding funnel: OnboardingService (#86) owns that one (LogOnboardingFunnelStepEvent). This
-- one measures the tutorial itself (who finished, who skipped, where hints showed); `funnel` swaps its logger.
-- Saving: `load` and `save` deps. Default: this server's memory only, so a rejoin to another server starts over,
-- until the player data service exists (see HANDOFF Known issues).
-- Spec: tests/integration/TutorialService.spec.luau

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local TutorialProgress = require(ReplicatedStorage.Shared.Tutorial.TutorialProgress)
local TutorialSteps = require(ReplicatedStorage.Shared.Tutorial.TutorialSteps)

type Saved = TutorialProgress.Saved
type Step = TutorialSteps.Step

local ATTRIBUTE = "Tutorial"
local TUNING = Config.Tutorial

export type Deps = {
	load: ((player: Player) -> unknown)?, -- may yield; nil means a new player; an error pauses the tutorial
	save: ((player: Player, saved: Saved) -> ())?,
	funnel: ((player: Player, step: number, name: string) -> ())?, -- default: AnalyticsService:LogFunnelStepEvent
	event: ((player: Player, name: string, field: string) -> ())?,
	now: (() -> number)?,
	isInGame: ((player: Player) -> boolean)?,
}

type Session = {
	saved: Saved,
	maxLogged: number,
	hinted: { [string]: boolean },
	lastRequest: number,
	windowStart: number,
	requests: number,
	character: RBXScriptConnection?,
}

local TutorialService = {}
TutorialService.__index = TutorialService

export type TutorialService = typeof(setmetatable(
	{} :: {
		_deps: Deps,
		_steps: { Step },
		_sessions: { [Player]: Session },
		_inRound: { [Player]: boolean },
		_playing: boolean,
		_memory: { [number]: Saved },
	},
	TutorialService
))

local function defaultFunnel(player: Player, step: number, name: string)
	AnalyticsService:LogFunnelStepEvent(player, TUNING.FunnelName, nil, step, name)
end

local function defaultEvent(player: Player, name: string, field: string)
	AnalyticsService:LogCustomEvent(player, name, 1, { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = field })
end

local function isInGame(player: Player): boolean
	return player.Parent == Players
end

function TutorialService.new(deps: Deps): TutorialService
	local steps = TutorialSteps.list
	TutorialProgress.validate(steps)
	return setmetatable({
		_deps = deps,
		_steps = steps,
		_sessions = {},
		_inRound = {},
		_playing = false,
		_memory = {},
	}, TutorialService)
end

local function now(self: TutorialService): number
	return if self._deps.now then self._deps.now() else os.clock()
end

-- Analytics never break the tutorial.
local function tryCall(label: string, fn: (...any) -> (), ...: any)
	xpcall(fn, function(err)
		warn(`[TutorialService] {label}: {err}`)
	end, ...)
end

-- Forward only, once each: replays and old steps finished late don't muddy the funnel.
local function logFunnel(self: TutorialService, player: Player, session: Session, name: string)
	local step = TutorialProgress.funnelStep(self._steps, name)
	if step == nil or step <= session.maxLogged then
		return
	end
	session.maxLogged = step
	tryCall("funnel", self._deps.funnel or defaultFunnel, player, step, name)
end

local function logEvent(self: TutorialService, player: Player, name: string, field: string)
	tryCall("event", self._deps.event or defaultEvent, player, name, field)
end

local function commit(self: TutorialService, player: Player, session: Session)
	local save = self._deps.save
	if save then
		tryCall("save", save, player, session.saved)
	else
		self._memory[player.UserId] = session.saved
	end
	player:SetAttribute(ATTRIBUTE, HttpService:JSONEncode(TutorialProgress.view(session.saved, self._steps)))
end

-- Starts tracking a player: loads their progress (may yield) and publishes it.
function TutorialService.attach(self: TutorialService, player: Player)
	local load = self._deps.load
	local ok, raw = pcall(function(): unknown
		return if load then load(player) else self._memory[player.UserId]
	end)
	if not ok then
		warn(`[TutorialService] load failed, tutorial paused for {player.Name}: {raw}`) -- never reset a failed load
		return
	end
	local inGame: (Player) -> boolean = self._deps.isInGame or isInGame
	if not inGame(player) then
		return
	end
	local session: Session = {
		saved = TutorialProgress.sanitize(raw, self._steps, TutorialSteps.renamed),
		maxLogged = 0,
		hinted = {},
		lastRequest = -math.huge,
		windowStart = now(self),
		requests = 0,
	}
	self._sessions[player] = session
	if not session.saved.finished then
		logFunnel(self, player, session, "Joined")
	end
	commit(self, player, session)
end

-- Saves and forgets a player who left.
function TutorialService.detach(self: TutorialService, player: Player)
	local session = self._sessions[player]
	if session then
		if session.character then
			session.character:Disconnect()
		end
		local save = self._deps.save
		if save then
			tryCall("save", save, player, session.saved)
		end
	end
	self._sessions[player] = nil
	self._inRound[player] = nil
end

-- Completes the player's open steps that listen for `signal`. Off-step signals are ignored.
function TutorialService.signal(self: TutorialService, player: Player, signal: string)
	local session = self._sessions[player]
	if session == nil or session.saved.finished then
		return
	end
	local completed = TutorialProgress.signal(session.saved, self._steps, signal)
	if #completed == 0 then
		return
	end
	for _, id in completed do
		logFunnel(self, player, session, id)
	end
	if session.saved.finished then
		logFunnel(self, player, session, "Finished")
	end
	commit(self, player, session)
end

-- RoundService's PhaseChanged, with everyone in the server.
function TutorialService.onPhaseChanged(self: TutorialService, phase: string, players: { Player })
	self._playing = phase == "Playing"
	if phase == "Playing" then
		table.clear(self._inRound)
		for _, player in players do
			if player:GetAttribute("RoundStatus") == "Alive" then
				self._inRound[player] = true
				self:signal(player, "RoundStarted")
			end
		end
	elseif phase == "Results" then
		for player in self._inRound do
			self:signal(player, "RoundEnded")
		end
		table.clear(self._inRound)
	else
		table.clear(self._inRound)
	end
end

-- A shove happened (ShoveService.Shoved, wired in init.server.luau: only shoves the server carried out).
function TutorialService.onShove(self: TutorialService, player: Player)
	if self._playing and player:GetAttribute("RoundStatus") == "Alive" then
		self:signal(player, "Shoved")
	end
end

-- Listens for the server ragdolling this character. One character at a time per player.
function TutorialService.watchCharacter(self: TutorialService, player: Player, character: Model)
	local session = self._sessions[player]
	if session == nil then
		return
	end
	if session.character then
		session.character:Disconnect()
	end
	session.character = character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		if character:GetAttribute("Ragdolled") == true and self._playing and self._inRound[player] then
			self:signal(player, "Ragdolled")
		end
	end)
end

-- Rate limit first, before anything the client sent is read.
local function allowRequest(self: TutorialService, session: Session): boolean
	local t = now(self)
	if t - session.windowStart > TUNING.RequestWindowSeconds then
		session.windowStart = t
		session.requests = 0
	end
	session.requests += 1
	if session.requests > TUNING.MaxRequestsPerWindow or t - session.lastRequest < TUNING.MinRequestGapSeconds then
		return false
	end
	session.lastRequest = t
	return true
end

-- Remotes.Tutorial: (action: "skip" | "hint", stepId: string?). Anything else is dropped quietly.
function TutorialService.request(self: TutorialService, player: Player, action: unknown, stepId: unknown)
	local session = self._sessions[player]
	if session == nil or not allowRequest(self, session) then
		return
	end
	if action == "skip" then
		local firstOpen = TutorialProgress.active(session.saved, self._steps)[1] or "none"
		if TutorialProgress.skip(session.saved) then
			logEvent(self, player, "TutorialSkipped", firstOpen)
			commit(self, player, session)
		end
	elseif action == "hint" then
		if type(stepId) ~= "string" or #stepId > TutorialProgress.MAX_ID_LENGTH or session.hinted[stepId] then
			return
		end
		if table.find(TutorialProgress.active(session.saved, self._steps), stepId) == nil then
			return
		end
		session.hinted[stepId] = true
		logEvent(self, player, "TutorialHintShown", stepId)
	end
end

-- How many players it holds state for. Used by specs to catch leaks.
function TutorialService.trackedCount(self: TutorialService): number
	local n = 0
	for _ in self._sessions do
		n += 1
	end
	return n
end

function TutorialService.isDone(self: TutorialService, player: Player, stepId: string): boolean
	local session = self._sessions[player]
	return session ~= nil and session.saved.done[stepId] == true
end

-- Connects the remotes and the player lifecycle. RoundService's PhaseChanged is wired in init.server.luau.
function TutorialService.start(self: TutorialService)
	-- lihfolk-ignore: remote-unvalidated-args (request rate limits, then checks the action, id length and open step)
	Remotes.Tutorial.OnServerEvent:Connect(function(player: Player, action: unknown, stepId: unknown)
		self:request(player, action, stepId)
	end)
	local function join(player: Player)
		self:attach(player)
		player.CharacterAdded:Connect(function(character)
			self:watchCharacter(player, character)
		end)
		if player.Character then
			self:watchCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		self:detach(player)
	end)
end

return TutorialService
