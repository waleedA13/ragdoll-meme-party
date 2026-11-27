--!strict
-- Server entry point. Services live in ./services and are started from here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local RagdollService = require(script.services.RagdollService)
local RoundService = require(script.services.RoundService)

print(`[Server] {Config.GameName} v{Config.Version} starting`)

RagdollService.start()

-- Round loop. Clients read ReplicatedStorage.RoundState's attributes (Phase, PhaseEndsAt).
local roundState = Instance.new("Folder")
roundState.Name = "RoundState"
roundState.Parent = ReplicatedStorage

local rounds = RoundService.new({
	config = Config.Round,
	now = function()
		return workspace:GetServerTimeNow()
	end,
	getPlayerCount = function()
		return #Players:GetPlayers()
	end,
	stateFolder = roundState,
})

RunService.Heartbeat:Connect(function(dt)
	rounds:step(dt)
end)
