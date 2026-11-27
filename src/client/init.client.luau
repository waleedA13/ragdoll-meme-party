--!strict
-- Client entry point. Controllers live in ./controllers and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RagdollController = require(script.controllers.RagdollController)
local RoundHudController = require(script.controllers.RoundHudController)

print(`[Client] {Config.GameName} v{Config.Version} loaded`)

RagdollController.start()
RoundHudController.start()
