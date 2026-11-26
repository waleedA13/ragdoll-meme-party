--!strict
-- Server entry point. Services live in ./services and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RagdollService = require(script.services.RagdollService)

print(`[Server] {Config.GameName} v{Config.Version} starting`)

RagdollService.start()
