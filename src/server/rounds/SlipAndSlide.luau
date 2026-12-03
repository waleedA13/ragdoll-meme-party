--!strict
-- Round 1: slide from the start to the finish. Finish order decides the points.
-- The arena (Workspace.Arenas.SlipAndSlide) holds parts tagged with CollectionService tags:
--   SlipStart: where players spawn (the first one found is used)
--   SlipFinish: touching it records your finish
--   KillZone: touching it ragdolls you and sends you back to the start
--   SlipGate: closed between rounds; opened (no collision, invisible) while the round runs
-- Players who respawn during the round (reset, died, joined late) are sent back to the start.
-- Round players get the Classic touch camera while it runs (CourseTouchCamera), put back on stop.
-- Spec: tests/integration/SlipAndSlide.spec.luau

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CourseTouchCamera = require(script.Parent.CourseTouchCamera)
local RagdollService = require(script.Parent.Parent.services.RagdollService)
local Scoring = require(ReplicatedStorage.Shared.Round.Scoring)
local Types = require(ReplicatedStorage.Shared.Types)

local SPAWN_HEIGHT = 4 -- studs above the start part
local SPAWN_SPACING = 4 -- studs between players side by side

local SlipAndSlide = {
	name = "SlipAndSlide",
}

-- State of the round in progress. `players` is nil when no round is running.
local players: { Player }? = nil
local finishOrder: { Player } = {}
local finished: { [Player]: boolean } = {}
local startPart: BasePart? = nil
local connections: { RBXScriptConnection } = {}
-- Each gate's own CanCollide and Transparency, put back when the round stops.
local gates: { [BasePart]: { canCollide: boolean, transparency: number } } = {}

local function taggedIn(arena: Instance, tag: string): { BasePart }
	local parts = {}
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(arena) then
			table.insert(parts, instance)
		end
	end
	return parts
end

local function inRound(player: Player): boolean
	return players ~= nil and table.find(players, player) ~= nil
end

local function sendToStart(player: Player, slot: number, character: Model?)
	character = character or player.Character
	if not character or not startPart then
		return
	end
	local count = if players then #players else 1
	local offset = (slot - (count + 1) / 2) * SPAWN_SPACING
	character:PivotTo(startPart.CFrame * CFrame.new(offset, SPAWN_HEIGHT, 0))
end

-- Only the player's current character counts, so a touch from an old body or another model is ignored.
local function playerFromHit(hit: BasePart): Player?
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if player and inRound(player) then
		return player
	end
	return nil
end

function SlipAndSlide.onFinish(player: Player)
	if not inRound(player) or finished[player] then
		return
	end
	finished[player] = true
	table.insert(finishOrder, player)
end

function SlipAndSlide.onKillZone(player: Player)
	if not inRound(player) or finished[player] then
		return
	end
	local character = player.Character
	if character then
		RagdollService.ragdoll(character)
	end
	sendToStart(player, table.find(players :: { Player }, player) :: number)
end

-- A player who leaves mid-round keeps no saved camera mode, so stop doesn't touch them.
function SlipAndSlide.onPlayerRemoving(player: Player)
	if inRound(player) then
		CourseTouchCamera.forget(player)
	end
end

-- Spawn placement runs after CharacterAdded and parenting. Move on the next frame after parenting.
local function onCharacterAdded(player: Player, character: Model)
	if not character:WaitForChild("HumanoidRootPart", 5) then
		return
	end
	local deadline = os.clock() + 5
	repeat
		task.wait()
		if not inRound(player) or player.Character ~= character or os.clock() >= deadline then
			return
		end
	until character:IsDescendantOf(workspace)
	local slot = players and table.find(players, player)
	if slot and not finished[player] and player.Character == character then
		-- The mode is a Player property, so it survives a respawn. This guards against anything else changing it
		-- mid-round; the integration spec sets Follow by hand to check it.
		CourseTouchCamera.lock({ player })
		sendToStart(player, slot, character)
	end
end

local function openGates(arena: Instance)
	for _, gate in taggedIn(arena, "SlipGate") do
		gates[gate] = { canCollide = gate.CanCollide, transparency = gate.Transparency }
		gate.CanCollide = false
		gate.Transparency = 1
	end
end

local function closeGates()
	for gate, saved in gates do
		gate.CanCollide = saved.canCollide
		gate.Transparency = saved.transparency
	end
	table.clear(gates)
end

function SlipAndSlide.start(arena: Instance, roundPlayers: { Player })
	SlipAndSlide.stop()

	players = table.clone(roundPlayers)
	startPart = taggedIn(arena, "SlipStart")[1]
	if not startPart then
		warn(`[SlipAndSlide] no part tagged SlipStart in {arena:GetFullName()}`)
	end

	for slot, player in roundPlayers do
		sendToStart(player, slot)
		table.insert(
			connections,
			player.CharacterAdded:Connect(function(character)
				onCharacterAdded(player, character)
			end)
		)
	end
	openGates(arena)
	CourseTouchCamera.lock(roundPlayers)
	table.insert(connections, Players.PlayerRemoving:Connect(SlipAndSlide.onPlayerRemoving))

	for _, part in taggedIn(arena, "SlipFinish") do
		table.insert(
			connections,
			part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				if player then
					SlipAndSlide.onFinish(player)
				end
			end)
		)
	end
	for _, part in taggedIn(arena, "KillZone") do
		table.insert(
			connections,
			part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				if player then
					SlipAndSlide.onKillZone(player)
				end
			end)
		)
	end
end

function SlipAndSlide.stop(): Types.RoundResults
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	closeGates()
	CourseTouchCamera.restore()

	local results: Types.RoundResults = {
		finishOrder = finishOrder,
		points = Scoring.fromFinishOrder(finishOrder, players or {}),
	}

	players = nil
	finishOrder = {}
	finished = {}
	startPart = nil
	return results
end

return SlipAndSlide
