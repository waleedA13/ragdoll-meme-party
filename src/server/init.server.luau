--!strict
-- Server entry point. Services live in ./services and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(`[Server] {Config.GameName} v{Config.Version} starting`)
