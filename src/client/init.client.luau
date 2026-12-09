--!strict
-- Client entry point. Controllers live in ./controllers and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CourseCameraController = require(script.controllers.CourseCameraController)
local KnockbackController = require(script.controllers.KnockbackController)
local RagdollController = require(script.controllers.RagdollController)
local RoundHudController = require(script.controllers.RoundHudController)
local ShopController = require(script.controllers.ShopController)
local ShoveController = require(script.controllers.ShoveController)
local SpectateController = require(script.controllers.SpectateController)
local WordlessCueController = require(script.controllers.WordlessCueController)

print(`[Client] {Config.GameName} v{Config.Version} loaded`)

CourseCameraController.start()
KnockbackController.start()
RagdollController.start()
RoundHudController.start()
ShoveController.start()
SpectateController.start()
ShopController.start()
WordlessCueController.start()
