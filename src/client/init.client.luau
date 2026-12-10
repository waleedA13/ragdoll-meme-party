--!strict
-- Client entry point. Controllers live in ./controllers and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ArenaAmbienceController = require(script.controllers.ArenaAmbienceController)
local BowlingController = require(script.controllers.BowlingController)
local CourseCameraController = require(script.controllers.CourseCameraController)
local KnockbackController = require(script.controllers.KnockbackController)
local KnockoutSoundController = require(script.controllers.KnockoutSoundController)
local RagdollController = require(script.controllers.RagdollController)
local RoundHudController = require(script.controllers.RoundHudController)
local ShopController = require(script.controllers.ShopController)
local ShoveController = require(script.controllers.ShoveController)
local SpectateController = require(script.controllers.SpectateController)
local TutorialController = require(script.controllers.TutorialController)
local WordlessCueController = require(script.controllers.WordlessCueController)

print(`[Client] {Config.GameName} v{Config.Version} loaded`)

ArenaAmbienceController.start()
BowlingController.start()
CourseCameraController.start()
KnockbackController.start()
KnockoutSoundController.start()
RagdollController.start()
RoundHudController.start()
ShoveController.start()
SpectateController.start()
ShopController.start()
TutorialController.start()
WordlessCueController.start()
