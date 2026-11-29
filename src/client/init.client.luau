--!strict
-- Client entry point. Controllers live in ./controllers and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KnockbackController = require(script.controllers.KnockbackController)
local RagdollController = require(script.controllers.RagdollController)
local RoundHudController = require(script.controllers.RoundHudController)
local SpectateController = require(script.controllers.SpectateController)

print(`[Client] {Config.GameName} v{Config.Version} loaded`)

KnockbackController.start()
RagdollController.start()
RoundHudController.start()
SpectateController.start()
