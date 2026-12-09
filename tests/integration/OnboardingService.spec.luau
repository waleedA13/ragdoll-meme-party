--!strict
-- Test runs have no real players and AnalyticsService only logs in published games, so players are stand-ins
-- and the logger is a fake that records each call. The real AnalyticsService call is checked in a published
-- RMP - Test session (the Creator Hub funnel can take a day to show it).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local OnboardingService = require(ServerScriptService.Server.services.OnboardingService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function fakePlayer(name: string): Player
	return ({ Name = name } :: any) :: Player
end

type Logged = { player: Player, step: number, name: string }

-- A service whose logger records every call. `inRound` and `left` stand in for RoundStatus and leaving.
local function setup()
	local logged: { Logged } = {}
	local inRound: { [Player]: boolean } = {}
	local left: { [Player]: boolean } = {}
	local failing = { on = false }
	local service = OnboardingService.new({
		logStep = function(player: Player, step: number, name: string)
			if failing.on then
				error("rate limited")
			end
			table.insert(logged, { player = player, step = step, name = name })
		end,
		isInRound = function(player: Player)
			return inRound[player] == true
		end,
		isInGame = function(player: Player)
			return not left[player]
		end,
	})
	return service, logged, inRound, left, failing
end

-- The step numbers logged for `player`, in the order they were logged.
local function stepsOf(logged: { Logged }, player: Player): { number }
	local out = {}
	for _, entry in logged do
		if entry.player == player then
			table.insert(out, entry.step)
		end
	end
	return out
end

-- One full round loop with the players in `inRound` playing.
local function playRound(service: any)
	service:onPhaseChanged("Voting")
	service:onPhaseChanged("Playing")
	service:onPhaseChanged("Results")
	service:onPhaseChanged("Lobby")
end

describe("OnboardingService", function()
	it("logs Joined as step 1 when a player joins", function()
		local service, logged = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		expect(#logged).toBe(1)
		expect(logged[1].player).toBe(player)
		expect(logged[1].step).toBe(1)
		expect(logged[1].name).toBe("Joined")
	end)

	it("logs all six steps once, in order, with their names, over a player's first two rounds", function()
		local service, logged, inRound = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		inRound[player] = true
		service:onPhaseChanged("Voting")
		service:onPhaseChanged("Playing")
		service:onShove(player)
		service:onShove(player)
		service:onRagdolled(player)
		service:onPhaseChanged("Results")
		service:onPhaseChanged("Lobby")
		playRound(service)
		playRound(service)
		service:onShove(player)

		expect(stepsOf(logged, player)).toEqual({ 1, 2, 3, 4, 5, 6 })
		local names = {}
		for _, entry in logged do
			table.insert(names, entry.name)
		end
		expect(names).toEqual({
			"Joined",
			"First round started",
			"First shove",
			"First ragdoll",
			"First round finished",
			"Second round started",
		})
	end)

	it("counts only rounds the player is in, not a round that started before they joined", function()
		local service, logged, inRound = setup()
		local player = fakePlayer("Late")
		service:playerAdded(player)
		-- Joined mid-loop: not in this round (no RoundStatus).
		playRound(service)
		expect(stepsOf(logged, player)).toEqual({ 1 })
		inRound[player] = true
		service:onPhaseChanged("Playing")
		expect(stepsOf(logged, player)).toEqual({ 1, 2 })
	end)

	it("logs a ragdoll that came before the first shove right after that shove", function()
		local service, logged, inRound = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		inRound[player] = true
		service:onPhaseChanged("Playing")
		service:onRagdolled(player)
		expect(stepsOf(logged, player)).toEqual({ 1, 2 })
		service:onShove(player)
		expect(stepsOf(logged, player)).toEqual({ 1, 2, 3, 4 })
	end)

	it("finishes the first round at Results for a player who was in it, eliminated or not", function()
		local service, logged, inRound = setup()
		local a, b = fakePlayer("A"), fakePlayer("B")
		for _, player in { a, b } do
			service:playerAdded(player)
			inRound[player] = true
		end
		service:onPhaseChanged("Playing")
		service:onShove(a)
		service:onShove(b)
		service:onRagdolled(a)
		service:onRagdolled(b)
		-- B is knocked out mid-round. RoundStatus is still set until the round stops.
		service:onPhaseChanged("Results")
		expect(stepsOf(logged, a)).toEqual({ 1, 2, 3, 4, 5 })
		expect(stepsOf(logged, b)).toEqual({ 1, 2, 3, 4, 5 })
	end)

	it("never logs for a player who left, and forgets them", function()
		local service, logged, inRound = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		inRound[player] = true
		service:onPhaseChanged("Playing")
		service:playerRemoving(player)
		expect(service:trackedCount()).toBe(0)

		service:onShove(player)
		service:onRagdolled(player)
		service:onPhaseChanged("Results")
		playRound(service)
		expect(stepsOf(logged, player)).toEqual({ 1, 2 })
	end)

	it("skips a player who is already out of the game even before PlayerRemoving runs", function()
		local service, logged, inRound, left = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		inRound[player] = true
		left[player] = true
		service:onPhaseChanged("Playing")
		expect(stepsOf(logged, player)).toEqual({ 1 })
	end)

	it("keeps each player's funnel separate", function()
		local service, logged, inRound = setup()
		local a, b = fakePlayer("A"), fakePlayer("B")
		service:playerAdded(a)
		inRound[a] = true
		service:onPhaseChanged("Playing")
		service:playerAdded(b)
		service:onShove(a)
		expect(stepsOf(logged, a)).toEqual({ 1, 2, 3 })
		expect(stepsOf(logged, b)).toEqual({ 1 })
	end)

	it("adds a player only once", function()
		local service, logged = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		service:playerAdded(player)
		expect(stepsOf(logged, player)).toEqual({ 1 })
		expect(service:trackedCount()).toBe(1)
	end)

	it("keeps going when the logger errors, and the step stays logged as tried", function()
		local service, logged, inRound, _, failing = setup()
		local a, b = fakePlayer("A"), fakePlayer("B")
		failing.on = true
		service:playerAdded(a)
		failing.on = false
		service:playerAdded(b)
		inRound[a] = true
		service:onPhaseChanged("Playing")
		expect(stepsOf(logged, a)).toEqual({ 2 })
		expect(stepsOf(logged, b)).toEqual({ 1 })
	end)

	it("logs First ragdoll when the character's Ragdolled attribute turns true, then stops listening", function()
		local service, logged, inRound = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		inRound[player] = true
		service:onPhaseChanged("Playing")
		service:onShove(player)

		local character = Instance.new("Model")
		service:watchCharacter(player, character)
		character:SetAttribute("Ragdolled", false)
		task.wait()
		expect(stepsOf(logged, player)).toEqual({ 1, 2, 3 })
		character:SetAttribute("Ragdolled", true)
		task.wait()
		expect(stepsOf(logged, player)).toEqual({ 1, 2, 3, 4 })
		expect(service:listenerCount()).toBe(0)
		character:Destroy()
	end)

	it("logs First ragdoll for a character that is already ragdolled when watched", function()
		local service, logged = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		local character = Instance.new("Model")
		character:SetAttribute("Ragdolled", true)
		service:watchCharacter(player, character)
		-- Held until steps 2 and 3, but reached: nothing left to listen to.
		expect(stepsOf(logged, player)).toEqual({ 1 })
		expect(service:listenerCount()).toBe(0)
		character:Destroy()
	end)

	it("disconnects the character listener when the player leaves", function()
		local service = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		local character = Instance.new("Model")
		service:watchCharacter(player, character)
		expect(service:listenerCount()).toBe(1)
		service:playerRemoving(player)
		expect(service:listenerCount()).toBe(0)
		character:Destroy()
	end)

	it("replaces the listener when a new character spawns", function()
		local service = setup()
		local player = fakePlayer("A")
		service:playerAdded(player)
		local first, second = Instance.new("Model"), Instance.new("Model")
		service:watchCharacter(player, first)
		service:watchCharacter(player, second)
		expect(service:listenerCount()).toBe(1)
		first:Destroy()
		second:Destroy()
	end)
end)
