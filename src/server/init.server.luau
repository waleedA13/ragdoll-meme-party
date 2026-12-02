--!strict
-- Server entry point. Services live in ./services and are started from here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local EliminationService = require(script.services.EliminationService)
local RagdollService = require(script.services.RagdollService)
local RoundService = require(script.services.RoundService)
local ServerOwnedService = require(script.services.ServerOwnedService)
local ShoveService = require(script.services.ShoveService)
local SlipAndSlide = require(script.rounds.SlipAndSlide)

print(`[Server] {Config.GameName} v{Config.Version} starting`)

-- Creates ReplicatedStorage.Remotes now. Clients wait for it when their controllers load, so without this
-- the client entry point would hang until some server code first happened to require it.
require(ReplicatedStorage.Shared.Remotes)

RagdollService.start()
ShoveService.start()
ServerOwnedService.start() -- the server simulates moving hazards tagged ServerOwned (sweeper bars)

-- Round loop. Clients read ReplicatedStorage.RoundState's attributes (Phase, PhaseEndsAt).
local roundState = Instance.new("Folder")
roundState.Name = "RoundState"
roundState.Parent = ReplicatedStorage

-- Who is still in the round: Player.RoundStatus and RoundState.AliveCount attributes.
EliminationService.init({ stateFolder = roundState })
Players.PlayerRemoving:Connect(EliminationService.playerLeft)

local rounds = RoundService.new({
	config = Config.Round,
	now = function()
		return workspace:GetServerTimeNow()
	end,
	getPlayerCount = function()
		return #Players:GetPlayers()
	end,
	stateFolder = roundState,
	-- Arenas are built in Studio (RMP – Test), one folder per round in Workspace.Arenas.
	round = {
		-- Only the Round fields: the strict type check rejects the module's extra handlers (onFinish, onKillZone).
		round = { name = SlipAndSlide.name, start = SlipAndSlide.start, stop = SlipAndSlide.stop },
		getArena = function()
			local arenas = workspace:FindFirstChild("Arenas")
			return arenas and arenas:FindFirstChild(SlipAndSlide.name)
		end,
		getPlayers = function()
			return Players:GetPlayers()
		end,
		resetEliminations = EliminationService.reset,
	},
})

-- The shove only works while Playing, and each round's shove settings reset when Playing ends.
rounds.PhaseChanged.Event:Connect(ShoveService.onPhaseChanged)

RunService.Heartbeat:Connect(function(dt)
	rounds:step(dt)
	EliminationService.step(dt)
end)
