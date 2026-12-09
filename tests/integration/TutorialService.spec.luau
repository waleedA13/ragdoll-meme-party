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

type Log = { events: { string }, saves: number }

type Options = { load: ((Player) -> any)?, save: ((Player, any) -> ())?, inMemory: boolean? }

local function setup(opts: Options?)
	local log: Log = { events = {}, saves = 0 }
	local clock = 100
	local inMemory = opts ~= nil and opts.inMemory == true
	local service = TutorialService.new({
		-- inMemory: no load or save, the path that ships until the data service exists.
		load = if inMemory
			then nil
			else (opts and opts.load) or function()
					return nil -- a new player
				end,
		save = if inMemory
			then nil
			else (opts and opts.save) or function()
				log.saves += 1
			end,
		userId = function(player)
			return (player:GetAttribute("UserId") :: number?) or 0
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
	it("publishes the first step for a new player, and logs no funnel of its own (#86 owns the funnel)", function()
		local service, log = setup()
		local player = fakePlayer()
		service:attach(player)
		expect(stateOf(player).active).toEqual({ "lobby" })
		expect(stateOf(player).finished).toBe(false)
		expect(log.events).toEqual({})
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
		expect(log.events).toEqual({})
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

	it("remembers a finished player who leaves and rejoins the same server, with no load or save", function()
		local service, log = setup({ inMemory = true })
		local player = fakePlayer()
		player:SetAttribute("UserId", 42)
		service:attach(player)
		playRound(service, { player }, { player })
		expect(stateOf(player).finished).toBe(true)
		service:detach(player)
		local again = fakePlayer()
		again:SetAttribute("UserId", 42)
		service:attach(again)
		expect(stateOf(again).finished).toBe(true)
		expect(stateOf(again).active).toEqual({})
		local stranger = fakePlayer()
		stranger:SetAttribute("UserId", 7)
		service:attach(stranger)
		expect(stateOf(stranger).finished).toBe(false)
		expect(log.events).toEqual({ "TutorialFinished results" })
	end)

	it("drops a player's spawn listener when they leave", function()
		local service = setup()
		local player = fakePlayer()
		local spawned = Instance.new("BindableEvent")
		service:join(player, spawned.Event)
		expect(service:listenerCount()).toBe(1)
		service:detach(player)
		expect(service:listenerCount()).toBe(0)
		spawned:Destroy()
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
		expect(log.events).toEqual({})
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
		expect(log.events).toEqual({ "TutorialFinished results" })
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

	it("logs TutorialFinished once", function()
		local service, log = setup()
		local player = fakePlayer()
		service:attach(player)
		playRound(service, { player }, { player })
		playRound(service, { player }, { player })
		expect(log.events).toEqual({ "TutorialFinished results" })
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

	it("logs a hint once, only for an open step that has a stuck nudge", function()
		local service, log, advance = setup()
		local player = fakePlayer()
		service:attach(player)
		service:request(player, "hint", "shove") -- not open yet: the round hasn't started
		advance(1)
		player:SetAttribute("RoundStatus", "Alive")
		service:onPhaseChanged("Playing", { player })
		for _, id in { "lobby", "results", "ragdoll", "nope", "shove", "shove" } do
			advance(1)
			service:request(player, "hint", id)
		end
		expect(log.events).toEqual({ "TutorialHintShown shove" })
	end)

	it("lets a skip through right after a hint (the gap is for hints only)", function()
		local service, log = setup()
		local player = fakePlayer()
		service:attach(player)
		player:SetAttribute("RoundStatus", "Alive")
		service:onPhaseChanged("Playing", { player })
		service:request(player, "hint", "shove")
		service:request(player, "skip", nil)
		expect(log.events).toEqual({ "TutorialHintShown shove", "TutorialSkipped shove" })
		expect(stateOf(player).finished).toBe(true)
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

	it("rate limits requests per player, counting rejected ones", function()
		local service, log, advance = setup()
		local player = fakePlayer()
		service:attach(player)
		for _ = 1, 8 do
			service:request(player, "hint", "nope") -- each counts against the window, even though it does nothing
		end
		service:request(player, "skip", nil) -- the ninth in the window: dropped
		expect(stateOf(player).finished).toBe(false)
		advance(11)
		service:request(player, "skip", nil)
		expect(log.events).toEqual({ "TutorialSkipped lobby" })
	end)

	it("spaces hints at least the minimum gap apart", function()
		local service, log, advance = setup()
		local player = fakePlayer()
		service:attach(player)
		player:SetAttribute("RoundStatus", "Alive")
		service:onPhaseChanged("Playing", { player })
		service:request(player, "hint", "nope")
		service:request(player, "hint", "shove") -- too soon after the last hint: dropped
		expect(log.events).toEqual({})
		advance(1)
		service:request(player, "hint", "shove")
		expect(log.events).toEqual({ "TutorialHintShown shove" })
	end)

	it("ignores a player it isn't tracking", function()
		local service, log = setup()
		service:request(fakePlayer(), "skip", nil)
		expect(log.events).toEqual({})
	end)
end)
