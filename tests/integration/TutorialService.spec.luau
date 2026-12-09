--!strict
-- The tutorial's server part (#163): it owns progress, completes steps from what the round already knows,
-- and takes only "skip" and "hint" from a client, rate limited, granting nothing.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local TutorialService = require(ServerScriptService.Server.services.TutorialService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Real Players can't be made in tests: a Folder carries the attributes, the rest is read by name.
local nextId = 0
local function fakePlayer(): Player
	nextId += 1
	local folder = Instance.new("Folder")
	folder.Name = `Player{nextId}`
	return (folder :: any) :: Player
end

local function stateOf(player: Player): any
	local raw = player:GetAttribute("Tutorial")
	return if type(raw) == "string" then HttpService:JSONDecode(raw) else nil
end

type Log = { funnel: { string }, events: { string }, saves: number }

local function setup(opts: { load: ((Player) -> any)?, save: ((Player, any) -> ())? }?)
	local log: Log = { funnel = {}, events = {}, saves = 0 }
	local clock = 100
	local service = TutorialService.new({
		load = (opts and opts.load) or function()
			return nil -- a new player
		end,
		save = (opts and opts.save) or function()
			log.saves += 1
		end,
		funnel = function(_player, step, name)
			table.insert(log.funnel, `{step} {name}`)
		end,
		event = function(_player, name, field)
			table.insert(log.events, `{name} {field}`)
		end,
		now = function()
			return clock
		end,
		isInGame = function()
			return true
		end,
	})
	local function advance(seconds: number)
		clock += seconds
	end
	return service, log, advance
end

-- One Playing and one Results with `inRound` alive in the round (EliminationService sets RoundStatus).
local function playRound(service: TutorialService.TutorialService, everyone: { Player }, inRound: { Player })
	for _, player in inRound do
		player:SetAttribute("RoundStatus", "Alive")
	end
	service:onPhaseChanged("Playing", everyone)
	for _, player in inRound do
		player:SetAttribute("RoundStatus", nil) -- the elimination reset clears it before Results is announced
	end
	service:onPhaseChanged("Results", everyone)
end

describe("TutorialService joining", function()
	it("publishes the first step and logs Joined for a new player", function()
		local service, log = setup()
		local player = fakePlayer()
		service:attach(player)
		expect(stateOf(player).active).toEqual({ "lobby" })
		expect(stateOf(player).finished).toBe(false)
		expect(log.funnel).toEqual({ "1 Joined" })
	end)

	it("logs nothing for a player who already finished, and publishes finished", function()
		local service, log = setup({
			load = function()
				return { done = { lobby = true, results = true }, finished = true }
			end,
		})
		local player = fakePlayer()
		service:attach(player)
		expect(stateOf(player).finished).toBe(true)
		expect(log.funnel).toEqual({})
	end)

	it("pauses the tutorial when loading fails, instead of starting it over", function()
		local service = setup({
			load = function()
				error("data not ready")
			end,
		})
		local player = fakePlayer()
		service:attach(player)
		expect(player:GetAttribute("Tutorial")).toBeNil()
		expect(service:trackedCount()).toBe(0)
	end)

	it("saves and forgets a player who leaves", function()
		local service, log = setup()
		local player = fakePlayer()
		service:attach(player)
		local before = log.saves
		service:detach(player)
		expect(log.saves).toBe(before + 1)
		expect(service:trackedCount()).toBe(0)
	end)

	it("only warns when saving fails", function()
		local service = setup({
			save = function()
				error("store down")
			end,
		})
		local player = fakePlayer()
		expect(function()
			service:attach(player)
			service:detach(player)
		end).never.toThrow()
	end)
end)

describe("TutorialService steps from the round", function()
	it("completes the lobby step when the player's first round starts with them in it", function()
		local service, log = setup()
		local player, lateJoiner = fakePlayer(), fakePlayer()
		service:attach(player)
		service:attach(lateJoiner)
		player:SetAttribute("RoundStatus", "Alive")
		service:onPhaseChanged("Playing", { player, lateJoiner })
		expect(service:isDone(player, "lobby")).toBe(true)
		expect(service:isDone(lateJoiner, "lobby")).toBe(false)
		expect(table.find(log.funnel, "2 lobby")).never.toBeNil()
	end)

	it("finishes the tutorial at Results for a player who was in the round", function()
		local service, log = setup()
		local player, joinedMidRound = fakePlayer(), fakePlayer()
		service:attach(player)
		player:SetAttribute("RoundStatus", "Alive")
		service:onPhaseChanged("Playing", { player })
		service:attach(joinedMidRound)
		player:SetAttribute("RoundStatus", nil)
		service:onPhaseChanged("Results", { player, joinedMidRound })
		expect(stateOf(player).finished).toBe(true)
		expect(service:isDone(joinedMidRound, "results")).toBe(false)
		expect(log.funnel[#log.funnel]).toBe("6 Finished")
	end)

	it("counts a shove only from a player alive in a round that is Playing", function()
		local service = setup()
		local player = fakePlayer()
		service:attach(player)
		player:SetAttribute("RoundStatus", "Alive")
		service:onShove(player) -- still in the lobby: the round hasn't started
		service:onPhaseChanged("Playing", { player })
		player:SetAttribute("RoundStatus", "Eliminated")
		service:onShove(player)
		expect(service:isDone(player, "shove")).toBe(false)
		player:SetAttribute("RoundStatus", "Alive")
		service:onShove(player)
		expect(service:isDone(player, "shove")).toBe(true)
	end)

	it("completes the ragdoll step when the server ragdolls the player's character in a round", function()
		local service = setup()
		local player = fakePlayer()
		service:attach(player)
		local character = Instance.new("Model")
		service:watchCharacter(player, character)
		character:SetAttribute("Ragdolled", true) -- a fall in the lobby, before the first round
		task.wait()
		expect(service:isDone(player, "ragdoll")).toBe(false)
		character:SetAttribute("Ragdolled", false)
		player:SetAttribute("RoundStatus", "Alive")
		service:onPhaseChanged("Playing", { player })
		character:SetAttribute("Ragdolled", true)
		task.wait()
		expect(service:isDone(player, "ragdoll")).toBe(true)
		character:Destroy()
	end)

	it("logs each funnel step once and never goes back", function()
		local service, log = setup()
		local player = fakePlayer()
		service:attach(player)
		playRound(service, { player }, { player })
		playRound(service, { player }, { player })
		expect(log.funnel).toEqual({ "1 Joined", "2 lobby", "5 results", "6 Finished" })
	end)
end)

describe("TutorialService requests from the client", function()
	it("skips on request, logs it, and finishes the tutorial", function()
		local service, log = setup()
		local player = fakePlayer()
		service:attach(player)
		service:request(player, "skip", nil)
		expect(stateOf(player).finished).toBe(true)
		expect(log.events).toEqual({ "TutorialSkipped lobby" })
	end)

	it("logs a hint once for the step on screen, and ignores hints for other steps", function()
		local service, log, advance = setup()
		local player = fakePlayer()
		service:attach(player)
		service:request(player, "hint", "lobby")
		advance(1)
		service:request(player, "hint", "lobby")
		advance(1)
		service:request(player, "hint", "results")
		advance(1)
		service:request(player, "hint", "nope")
		expect(log.events).toEqual({ "TutorialHintShown lobby" })
	end)

	it("drops anything that isn't a known action with a short string", function()
		local service, log, advance = setup()
		local player = fakePlayer()
		service:attach(player)
		for _, bad in { 5, true, {}, "grant", string.rep("s", 200) } :: { any } do
			service:request(player, bad, nil)
			advance(1)
		end
		service:request(player, "hint", string.rep("x", 200))
		advance(1)
		service:request(player, "hint", 0 / 0)
		expect(log.events).toEqual({})
		expect(stateOf(player).finished).toBe(false)
	end)

	it("rate limits requests per player", function()
		local service, log, advance = setup()
		local player = fakePlayer()
		service:attach(player)
		service:request(player, "hint", "nope") -- counts against the limit, even though it does nothing
		service:request(player, "skip", nil) -- too soon after the last one: dropped
		expect(log.events).toEqual({})
		advance(1)
		service:request(player, "skip", nil)
		expect(log.events).toEqual({ "TutorialSkipped lobby" })
	end)

	it("ignores a player it isn't tracking", function()
		local service, log = setup()
		service:request(fakePlayer(), "skip", nil)
		expect(log.events).toEqual({})
	end)
end)
