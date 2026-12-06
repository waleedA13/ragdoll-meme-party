--!strict
-- The knockout sound (#162). Plays "Knockout" when a player's RoundStatus goes from Alive to Eliminated:
-- your own at full volume and 2D (the camera is the listener, often 20 studs behind you), everyone else's at
-- the spot where they went out, quieter. Cosmetic only: it reads the RoundStatus attribute the server already
-- sets (EliminationService, #42) and sends nothing back.
-- Visual twins: your ELIMINATED banner (SpectateController) and, for others, their ragdoll going off the course.
-- Rules: src/shared/Audio/KnockoutSound.luau. Sound and ids: src/shared/Audio/SoundManifest.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KnockoutSound = require(ReplicatedStorage.Shared.Audio.KnockoutSound)
local Sfx = require(script.Parent.Parent.sfx.Sfx)

local KnockoutSoundController = {}

local ONLOOKER_PRIORITY = 3 -- below your own knockout (the def's 5), so a pile-up never cuts yours

local localPlayer = Players.LocalPlayer
local lastStatus: { [Player]: unknown } = {}
local connections: { [Player]: RBXScriptConnection } = {}

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function onStatusChanged(player: Player)
	local current = player:GetAttribute("RoundStatus")
	local previous = lastStatus[player]
	lastStatus[player] = current
	if not KnockoutSound.isKnockout(previous, current) then
		return
	end
	if player == localPlayer then
		Sfx.play("Knockout", nil, { volume = KnockoutSound.volumeFor(true) })
		return
	end
	local position = rootPosition(player)
	if position then
		Sfx.play("Knockout", position, { volume = KnockoutSound.volumeFor(false), priority = ONLOOKER_PRIORITY })
	end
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
	Sfx.preload({ "Knockout" })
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
