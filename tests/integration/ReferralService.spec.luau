--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ReferralService = require(ServerScriptService.Server.services.ReferralService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local JOINED = 111
local BROUGHT = 222

local CONFIG = {
	JoinedFriendBadgeId = JOINED,
	BroughtFriendBadgeId = BROUGHT,
	CharacterWaitSeconds = 15,
	SecondReadDelaySeconds = 3,
	AwardRetryDelays = { 5, 15 },
}

-- Stand-ins for Players: real ones can't be created in tests. Only UserId and Name are read.
local function fakePlayer(userId: number): Player
	return ({ UserId = userId, Name = `Player{userId}` } :: any) :: Player
end

type Options = {
	config: any?,
	-- Replaces the fake BadgeService's answer for one call. May error or yield; returns true to award.
	award: ((userId: number, badgeId: number) -> boolean)?,
	-- Join data per user id for each read in turn (a list), or the same data every read (anything else).
	reads: { [number]: { any } }?,
	-- Called inside each fake wait, and inside the wait for a character, so a spec can make a player leave there.
	onWait: ((seconds: number) -> ())?,
	onCharacterWait: ((player: Player) -> ())?,
}

-- A ReferralService fed fake join data, a fake server player list, fake waits and a fake BadgeService.
-- `calls` records every award attempt as "<userId>:<badgeId>"; `awarded` only the ones that returned true.
local function setup(options: Options?)
	local opts: Options = options or {}
	local joinData: { [number]: any } = {}
	local readCount: { [number]: number } = {}
	local inServer: { [number]: Player } = {}
	local calls: { string } = {}
	local awarded: { string } = {}
	local waits: { number } = {}
	local reads = 0

	local service = ReferralService.new({
		config = opts.config or CONFIG,
		getJoinData = function(player)
			reads += 1
			local userId = player.UserId
			readCount[userId] = (readCount[userId] or 0) + 1
			local perRead = opts.reads and opts.reads[userId]
			local data = if perRead then perRead[readCount[userId]] else joinData[userId]
			if data == "error" then
				error("GetJoinData failed")
			end
			return data
		end,
		getPlayerByUserId = function(userId)
			return inServer[userId]
		end,
		awardBadge = function(userId, badgeId)
			table.insert(calls, `{userId}:{badgeId}`)
			local result = if opts.award then opts.award(userId, badgeId) else true
			if result == true then
				table.insert(awarded, `{userId}:{badgeId}`)
			end
			return result
		end,
		wait = function(seconds)
			table.insert(waits, seconds)
			if opts.onWait then
				opts.onWait(seconds)
			end
		end,
		waitForCharacter = function(player, _timeout)
			if opts.onCharacterWait then
				opts.onCharacterWait(player)
			end
		end,
	})

	local t = {}
	t.service = service
	t.calls = calls
	t.awarded = awarded
	t.waits = waits
	t.players = inServer

	-- Joins a player with the given join data, the way init.server.luau's PlayerAdded does.
	function t.join(userId: number, data: any): Player
		local player = fakePlayer(userId)
		joinData[userId] = data
		readCount[userId] = 0
		inServer[userId] = player
		service:playerAdded(player)
		return player
	end

	function t.leave(userId: number)
		local player = inServer[userId]
		inServer[userId] = nil
		if player then
			service:playerRemoving(player)
		end
	end

	function t.reads(): number
		return reads
	end

	return t
end

type Harness = typeof(setup())

-- A fake award that yields until the spec settles it: "ok" (returns true), "false" or "throw".
local function heldAwards()
	local held: { { key: string, thread: thread } } = {}
	local function award(userId: number, badgeId: number): boolean
		table.insert(held, { key = `{userId}:{badgeId}`, thread = coroutine.running() })
		local outcome = coroutine.yield()
		if outcome == "throw" then
			error("AwardBadgeAsync failed")
		end
		return outcome == "ok"
	end
	local function settle(key: string, outcome: string)
		for index, entry in held do
			if entry.key == key then
				table.remove(held, index)
				task.spawn(entry.thread, outcome)
				return
			end
		end
		error(`no held award {key}`)
	end
	return award, settle, held
end

describe("ReferralService", function()
	describe("who gets which badge", function()
		it("awards Joined to the friend and Brought to the inviter in the same server, once", function()
			local t = setup()
			t.join(42, {})
			t.join(7, { ReferredByPlayerId = 42 })

			expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}` })
		end)

		it("awards Brought when the inviter loads after the friend", function()
			local t = setup()
			t.join(7, { ReferredByPlayerId = 42 })
			expect(t.awarded).toEqual({ `7:{JOINED}` })

			t.join(42, {})
			expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}` })
		end)

		it("gives no Brought to an inviter who arrives after the friend left", function()
			local t = setup()
			t.join(7, { ReferredByPlayerId = 42 })
			t.leave(7)
			t.join(42, {})

			expect(t.awarded).toEqual({ `7:{JOINED}` })
		end)

		it("gives the inviter Brought only once a session, however many friends join", function()
			local t = setup()
			t.join(42, {})
			t.join(7, { ReferredByPlayerId = 42 })
			t.join(8, { ReferredByPlayerId = 42 })

			expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}`, `8:{JOINED}` })
		end)

		it("awards only Joined when the inviter never comes to this server", function()
			local t = setup()
			t.join(7, { ReferredByPlayerId = 42 })

			expect(t.awarded).toEqual({ `7:{JOINED}` })
		end)

		it("ignores a self referral", function()
			local t = setup()
			t.join(7, { ReferredByPlayerId = 7 })

			expect(t.calls).toEqual({})
		end)

		it("ignores junk join data and a failing GetJoinData without erroring", function()
			local t = setup()
			t.join(42, {})
			t.join(1, { ReferredByPlayerId = "42" })
			t.join(2, { ReferredByPlayerId = 0 / 0 })
			t.join(3, { ReferredByPlayerId = math.huge })
			t.join(4, { ReferredByPlayerId = -42 })
			t.join(5, "junk")
			t.join(6, nil)
			t.join(9, "error")

			expect(t.calls).toEqual({})
		end)

		it("does nothing while the badge ids are nil, without reading join data", function()
			local config = table.clone(CONFIG) :: any
			config.JoinedFriendBadgeId = nil
			config.BroughtFriendBadgeId = nil
			local t = setup({ config = config })
			t.join(42, {})
			t.join(7, { ReferredByPlayerId = 42 })

			expect(t.calls).toEqual({})
			expect(t.reads()).toBe(0)
		end)
	end)

	describe("timing of the join data", function()
		it("reads the join data a second time, once, when the referral isn't there yet", function()
			local t = setup({ reads = { [7] = { {}, { ReferredByPlayerId = 42 } } } })
			t.join(42, {})
			t.join(7, nil)

			expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}` })
		end)

		it("stops after the second read when there is still no referral", function()
			local t = setup()
			t.join(7, {})

			expect(t.reads()).toBe(2)
			expect(t.waits).toEqual({ 3 })
			expect(t.calls).toEqual({})
		end)

		it("skips the second read for a player who left during the delay", function()
			local t: Harness
			t = setup({
				reads = { [7] = { {}, { ReferredByPlayerId = 42 } } },
				onWait = function()
					t.leave(7)
				end,
			})
			t.join(7, nil)

			expect(t.reads()).toBe(1)
			expect(t.calls).toEqual({})
		end)

		it("reads nothing for a player who left while their character loaded", function()
			local t: Harness
			t = setup({
				onCharacterWait = function(player)
					t.leave(player.UserId)
				end,
			})
			t.join(7, { ReferredByPlayerId = 42 })

			expect(t.reads()).toBe(0)
			expect(t.calls).toEqual({})
		end)
	end)

	describe("award calls that yield, fail or return false", function()
		it("calls the inviter's award once when two friends join while it is still running", function()
			local award, settle = heldAwards()
			local t = setup({ award = award })
			t.join(42, {})
			t.join(7, { ReferredByPlayerId = 42 })
			t.join(8, { ReferredByPlayerId = 42 })
			settle(`42:{BROUGHT}`, "ok")

			expect(t.calls).toEqual({ `7:{JOINED}`, `42:{BROUGHT}`, `8:{JOINED}` })
		end)

		it("treats a false answer as final for the session: no second call for that badge", function()
			local t = setup({
				award = function(userId)
					return userId ~= 42
				end,
			})
			t.join(42, {})
			t.join(7, { ReferredByPlayerId = 42 })
			t.join(8, { ReferredByPlayerId = 42 })

			expect(t.calls).toEqual({ `7:{JOINED}`, `42:{BROUGHT}`, `8:{JOINED}` })
			expect(t.waits).toEqual({ 3 }) -- only the inviter's own second read, no retry delay
		end)

		it("tries a throwing award again after each configured delay, then gives up", function()
			local t = setup({
				award = function(userId): boolean
					if userId == 7 then
						error("AwardBadgeAsync failed")
					end
					return true
				end,
			})
			t.join(7, { ReferredByPlayerId = 42 })

			expect(t.calls).toEqual({ `7:{JOINED}`, `7:{JOINED}`, `7:{JOINED}` })
			expect(t.waits).toEqual({ 5, 15 })
		end)

		it("succeeds on a retry after one throw", function()
			local throws = 1
			local t = setup({
				award = function(): boolean
					if throws > 0 then
						throws -= 1
						error("AwardBadgeAsync failed")
					end
					return true
				end,
			})
			t.join(7, { ReferredByPlayerId = 42 })

			expect(t.awarded).toEqual({ `7:{JOINED}` })
			expect(t.waits).toEqual({ 5 })
		end)

		it("lets a later friend earn the inviter's badge after every try threw", function()
			local failing = true
			local t = setup({
				award = function(userId, badgeId): boolean
					if failing and userId == 42 and badgeId == BROUGHT then
						error("AwardBadgeAsync failed")
					end
					return true
				end,
			})
			t.join(42, {})
			t.join(7, { ReferredByPlayerId = 42 })
			expect(t.awarded).toEqual({ `7:{JOINED}` })

			failing = false
			t.join(8, { ReferredByPlayerId = 42 })
			expect(t.awarded).toEqual({ `7:{JOINED}`, `8:{JOINED}`, `42:{BROUGHT}` })
		end)

		it("stops trying again once the player has left", function()
			local t: Harness
			t = setup({
				award = function(): boolean
					error("AwardBadgeAsync failed")
				end,
				onWait = function(seconds)
					if seconds == 5 then
						t.leave(7)
					end
				end,
			})
			t.join(7, { ReferredByPlayerId = 42 })

			expect(t.calls).toEqual({ `7:{JOINED}` })
		end)

		it("doesn't let a late failure from an earlier session touch the next session", function()
			local award, settle, held = heldAwards()
			local t = setup({ award = award })
			t.join(7, { ReferredByPlayerId = 42 })
			t.leave(7)
			t.join(7, { ReferredByPlayerId = 42 }) -- a new session: a new award call
			expect(t.calls).toEqual({ `7:{JOINED}`, `7:{JOINED}` })

			settle(`7:{JOINED}`, "throw") -- the first session's call fails late
			t.service:playerAdded(t.players[7]) -- a repeat join event in the second session

			expect(t.calls).toEqual({ `7:{JOINED}`, `7:{JOINED}` })
			expect(#held).toBe(1)
		end)

		it("doesn't let a late failure clear the next session's mark when no retries are set", function()
			local config = table.clone(CONFIG) :: any
			config.AwardRetryDelays = {}
			local award, settle = heldAwards()
			local t = setup({ config = config, award = award })
			t.join(7, { ReferredByPlayerId = 42 })
			t.leave(7)
			t.join(7, { ReferredByPlayerId = 42 })

			settle(`7:{JOINED}`, "throw") -- the first session's only try fails late
			t.service:playerAdded(t.players[7])

			expect(t.calls).toEqual({ `7:{JOINED}`, `7:{JOINED}` })
		end)
	end)
end)
