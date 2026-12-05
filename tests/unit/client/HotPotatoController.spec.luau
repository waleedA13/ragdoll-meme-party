--!strict
-- The pure parts of the Hot Potato client (#66): who holds a potato, and how fast the music plays.
-- The HUD, marker, model and blast are checked by playtest.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HotPotatoController = require(StarterPlayer.StarterPlayerScripts.Client.controllers.HotPotatoController)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function state(first: any, second: any): Folder
	local folder = Instance.new("Folder")
	folder:SetAttribute("PotatoHolderUserId", first)
	folder:SetAttribute("PotatoHolder2UserId", second)
	return folder
end

describe("HotPotatoController.holderIds", function()
	it("lists both holders", function()
		expect(HotPotatoController.holderIds(state(11, 22))).toEqual({ 11, 22 })
	end)

	it("skips 0 (nobody) and missing attributes", function()
		expect(HotPotatoController.holderIds(state(0, 0))).toEqual({})
		expect(HotPotatoController.holderIds(state(nil, nil))).toEqual({})
		expect(HotPotatoController.holderIds(state(0, 22))).toEqual({ 22 })
	end)

	it("lists a player once if both attributes name them", function()
		expect(HotPotatoController.holderIds(state(11, 11))).toEqual({ 11 })
	end)

	it("ignores values that aren't numbers", function()
		expect(HotPotatoController.holderIds(state("11", true))).toEqual({})
	end)
end)

describe("HotPotatoController.musicSpeed", function()
	it("starts at normal speed on cycle 1", function()
		expect(HotPotatoController.musicSpeed(1, false)).toBe(1)
	end)

	it("speeds up every cycle", function()
		local last = HotPotatoController.musicSpeed(1, false)
		for cycle = 2, 5 do
			local speed = HotPotatoController.musicSpeed(cycle, false)
			expect(speed > last).toBe(true)
			last = speed
		end
	end)

	it("stops speeding up before sudden death's speed", function()
		local fastest = HotPotatoController.musicSpeed(1, true)
		expect(HotPotatoController.musicSpeed(50, false) < fastest).toBe(true)
		expect(HotPotatoController.musicSpeed(50, true)).toBe(fastest)
	end)

	it("plays normal speed with no cycle yet", function()
		expect(HotPotatoController.musicSpeed(nil, false)).toBe(1)
		expect(HotPotatoController.musicSpeed("3", nil)).toBe(1)
	end)
end)
