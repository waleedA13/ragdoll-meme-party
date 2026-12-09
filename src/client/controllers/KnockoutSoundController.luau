--!strict
-- The knockout sound (#162). Plays when a player's RoundStatus goes from Alive to Eliminated: "Knockout" for
-- your own (2D, full volume), "KnockoutOther" for everyone else's (2D, quieter, pop only, throttled). Both are
-- 2D: the camera is the listener, and the server teleports a knocked-out body to the pad in the same frame it
-- sets RoundStatus, so another player's position here may already be the pad. Cosmetic only: it reads the
-- attribute the server sets (EliminationService, #42) and sends nothing back.
-- Visual twins: your ELIMINATED banner (SpectateController); for others, their body leaving the course.
-- Rules: src/shared/Audio/KnockoutSound.luau. Sound and ids: src/shared/Audio/SoundManifest.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KnockoutSound = require(ReplicatedStorage.Shared.Audio.KnockoutSound)
local Sfx = require(script.Parent.Parent.sfx.Sfx)

local KnockoutSoundController = {}

local localPlayer = Players.LocalPlayer
local lastStatus: { [Player]: unknown } = {}
local connections: { [Player]: RBXScriptConnection } = {}

local function onStatusChanged(player: Player)
	local current = player:GetAttribute("RoundStatus")
	local previous = lastStatus[player]
	lastStatus[player] = current
	-- The server sets the reason before the status (#98), so it is already here when the status changes.
	if not KnockoutSound.isKnockout(previous, current, player:GetAttribute("RoundStatusReason")) then
		return
	end
	-- Priorities live in the defs (yours 5, others' 3), so a crowd of other knockouts never cuts yours.
	Sfx.play(KnockoutSound.soundFor(player == localPlayer))
end

local function watch(player: Player)
	if connections[player] then
		return -- joined while start() ran: already watched from GetPlayers()
	end
	-- A late joiner starts from what is already true, so nobody already out plays a sound.
	lastStatus[player] = player:GetAttribute("RoundStatus")
	connections[player] = player:GetAttributeChangedSignal("RoundStatus"):Connect(function()
		onStatusChanged(player)
	end)
end

function KnockoutSoundController.start()
	Sfx.setupBuses()
	Sfx.preload({ KnockoutSound.OWN, KnockoutSound.OTHER })
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player: Player)
		local conn = connections[player]
		if conn then
			conn:Disconnect()
		end
		connections[player] = nil
		lastStatus[player] = nil
	end)
end

return KnockoutSoundController
