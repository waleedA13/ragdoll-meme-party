--!strict
-- Server entry point. Services live in ./services and are started from here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local EliminationService = require(script.services.EliminationService)
local LobbyService = require(script.services.LobbyService)
local OnboardingService = require(script.services.OnboardingService)
local RagdollService = require(script.services.RagdollService)
local ReferralService = require(script.services.ReferralService)
local RoundService = require(script.services.RoundService)
local ServerOwnedService = require(script.services.ServerOwnedService)
local ShoveService = require(script.services.ShoveService)
local TutorialService = require(script.services.TutorialService)
local HotPotatoRound = require(script.rounds.HotPotatoRound)
local RisingSoupRound = require(script.rounds.RisingSoupRound)
local SlipAndSlide = require(script.rounds.SlipAndSlide)

print(`[Server] {Config.GameName} v{Config.Version} starting`)

-- Creates ReplicatedStorage.Remotes now. Clients wait for it when their controllers load, so without this
-- the client entry point would hang until some server code first happened to require it.
require(ReplicatedStorage.Shared.Remotes)

RagdollService.start()
ShoveService.start()
ServerOwnedService.start() -- the server simulates moving hazards tagged ServerOwned (sweeper bars)

-- Friend referral badges (#87): read from each joiner's join data, never from a client. Off while the ids are nil.
-- playerAdded waits (bounded) for the first character and late join data, so each join runs in its own thread.
local referrals = ReferralService.new({ config = Config.Referral })
Players.PlayerAdded:Connect(function(player)
	referrals:playerAdded(player)
end)
Players.PlayerRemoving:Connect(function(player)
	referrals:playerRemoving(player)
end)
for _, player in Players:GetPlayers() do
	task.spawn(referrals.playerAdded, referrals, player)
end

-- Round loop. Clients read ReplicatedStorage.RoundState's attributes (Phase, PhaseEndsAt).
local roundState = Instance.new("Folder")
roundState.Name = "RoundState"
roundState.Parent = ReplicatedStorage

-- Who is still in the round: Player.RoundStatus and RoundState.AliveCount attributes.
EliminationService.init({ stateFolder = roundState })
Players.PlayerRemoving:Connect(EliminationService.playerLeft)

local function getPlayers(): { Player }
	return Players:GetPlayers()
end

local rounds = RoundService.new({
	config = Config.Round,
	now = function()
		return workspace:GetServerTimeNow()
	end,
	getPlayerCount = function()
		return #Players:GetPlayers()
	end,
	stateFolder = roundState,
	-- One is picked at random when each Voting phase ends, skipping rounds that need more players than are here.
	-- Arenas are built in Studio (RMP – Test), one folder per round in Workspace.Arenas.
	-- Only the Round fields in `round`: the strict type check rejects each module's extra functions.
	rounds = {
		{
			round = { name = SlipAndSlide.name, start = SlipAndSlide.start, stop = SlipAndSlide.stop },
			getArena = function()
				local arenas = workspace:FindFirstChild("Arenas")
				return arenas and arenas:FindFirstChild(SlipAndSlide.name)
			end,
			getPlayers = getPlayers,
			resetEliminations = EliminationService.reset,
		},
		{
			round = { name = HotPotatoRound.name, start = HotPotatoRound.start, stop = HotPotatoRound.stop },
			-- Hot Potato needs no arena, but a round whose arena is nil is skipped.
			getArena = function()
				return workspace
			end,
			getPlayers = getPlayers,
			resetEliminations = EliminationService.reset,
			onLastStanding = EliminationService.onLastStanding,
		},
		{
			round = { name = RisingSoupRound.name, start = RisingSoupRound.start, stop = RisingSoupRound.stop },
			getArena = RisingSoupRound.getArena, -- builds a placeholder until the real bowl (#67) is in the place
			getPlayers = getPlayers,
			resetEliminations = EliminationService.reset,
			onLastStanding = EliminationService.onLastStanding,
		},
	},
})

-- Hot Potato ends itself when it's decided without a last-standing call (best of 3, a shared 1st at the cap).
HotPotatoRound.init({
	endRound = function(reason: string)
		rounds:endRoundEarly(reason)
	end,
})

-- The shove only works while Playing, and each round's shove settings reset when Playing ends.
rounds.PhaseChanged.Event:Connect(ShoveService.onPhaseChanged)

-- Everyone goes back to the lobby spawn when the Lobby begins after Results (after the round's stop and reset).
local lobby = LobbyService.new({ getPlayers = getPlayers })
rounds.PhaseChanged.Event:Connect(function(phase)
	lobby:onPhaseChanged(phase)
end)

-- The first-minute tutorial (#163): steps complete from the round's own phases, shoves and ragdolls.
local tutorial = TutorialService.new({})
tutorial:start()
rounds.PhaseChanged.Event:Connect(function(phase)
	tutorial:onPhaseChanged(phase, Players:GetPlayers())
end)

-- Onboarding funnel (#86): each player's first session as AnalyticsService funnel steps, from server state only.
local onboarding = OnboardingService.new({})
onboarding:start()
rounds.PhaseChanged.Event:Connect(function(phase)
	onboarding:onPhaseChanged(phase)
end)
ShoveService.Shoved.Event:Connect(function(player)
	onboarding:onShove(player)
	tutorial:onShove(player)
end)

RunService.Heartbeat:Connect(function(dt)
	rounds:step(dt)
	EliminationService.step(dt)
end)
