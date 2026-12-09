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

-- Stand-ins for Players: real ones can't be created in tests. Only UserId and Name are read.
local function fakePlayer(userId: number): Player
	return ({ UserId = userId, Name = `Player{userId}` } :: any) :: Player
end

type Setup = {
	badges: { JoinedFriendBadgeId: number?, BroughtFriendBadgeId: number? }?,
	failAward: ((userId: number, badgeId: number) -> boolean)?,
}

-- A ReferralService fed fake join data, a fake server player list and a fake BadgeService that records
-- every award as "<userId>:<badgeId>".
local function setup(options: Setup?)
	local opts: Setup = options or {}
	local joinData: { [Player]: any } = {}
	local inServer: { [number]: Player } = {}
	local awarded: { string } = {}
	local joinDataReads = 0
	local service = ReferralService.new({
		badges = opts.badges or { JoinedFriendBadgeId = JOINED, BroughtFriendBadgeId = BROUGHT },
		getJoinData = function(player)
			joinDataReads += 1
			local data = joinData[player]
			if data == "error" then
				error("GetJoinData failed")
			end
			return data
		end,
		getPlayerByUserId = function(userId)
			return inServer[userId]
		end,
		awardBadge = function(userId, badgeId)
			if opts.failAward and opts.failAward(userId, badgeId) then
				error("AwardBadgeAsync failed")
			end
			table.insert(awarded, `{userId}:{badgeId}`)
			return true
		end,
	})

	-- Joins a player with the given join data, the way init.server.luau's PlayerAdded does.
	local function join(userId: number, data: any): Player
		local player = fakePlayer(userId)
		joinData[player] = data
		inServer[userId] = player
		service:playerAdded(player)
		return player
	end

	local function leave(player: Player)
		inServer[player.UserId] = nil
		service:playerRemoving(player)
	end

	return {
		service = service,
		join = join,
		leave = leave,
		awarded = awarded,
		reads = function()
			return joinDataReads
		end,
	}
end

describe("ReferralService", function()
	it("awards Joined to the friend and Brought to the inviter in the same server, once", function()
		local t = setup()
		t.join(42, {})
		t.join(7, { ReferredByPlayerId = 42 })

		expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}` })
	end)

	it("gives the inviter Brought only once a session, however many friends join", function()
		local t = setup()
		t.join(42, {})
		t.join(7, { ReferredByPlayerId = 42 })
		t.join(8, { ReferredByPlayerId = 42 })

		expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}`, `8:{JOINED}` })
	end)

	it("awards only Joined when the inviter isn't in this server", function()
		local t = setup()
		t.join(7, { ReferredByPlayerId = 42 })

		expect(t.awarded).toEqual({ `7:{JOINED}` })
	end)

	it("ignores a self referral", function()
		local t = setup()
		t.join(7, { ReferredByPlayerId = 7 })

		expect(t.awarded).toEqual({})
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

		expect(t.awarded).toEqual({})
	end)

	it("does nothing while the badge ids are nil, without reading join data", function()
		local t = setup({ badges = {} })
		t.join(42, {})
		t.join(7, { ReferredByPlayerId = 42 })

		expect(t.awarded).toEqual({})
		expect(t.reads()).toBe(0)
	end)

	it("keeps going when an award fails, and a later friend can still earn the inviter's badge", function()
		local failOnce = true
		local t = setup({
			failAward = function(userId, badgeId)
				if userId == 42 and badgeId == BROUGHT and failOnce then
					failOnce = false
					return true
				end
				return false
			end,
		})
		t.join(42, {})
		t.join(7, { ReferredByPlayerId = 42 })
		expect(t.awarded).toEqual({ `7:{JOINED}` })

		t.join(8, { ReferredByPlayerId = 42 })
		expect(t.awarded).toEqual({ `7:{JOINED}`, `8:{JOINED}`, `42:{BROUGHT}` })
	end)

	it("forgets a player's awards when they leave, so the next session starts fresh", function()
		local t = setup()
		t.join(42, {})
		local friend = t.join(7, { ReferredByPlayerId = 42 })
		t.join(7, { ReferredByPlayerId = 42 })
		expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}` })

		t.leave(friend)
		t.join(7, { ReferredByPlayerId = 42 })
		expect(t.awarded).toEqual({ `7:{JOINED}`, `42:{BROUGHT}`, `7:{JOINED}` })
	end)
end)
