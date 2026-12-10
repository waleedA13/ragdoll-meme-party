--!strict
-- The shove's real defs (SoundManifest, ShoveSound) through the real kit: the voice budget and that a crowd's
-- shoves never take a voice from your own. Plays 2D so the distance gate stays out of it. A voice counts as
-- live while it plays or loads, which is what these specs count; how it sounds is checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShoveSound = require(ReplicatedStorage.Shared.Audio.ShoveSound)
local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

-- Past the kit's per-name cooldown, so each play is a separate shove.
local GAP = SoundManifest.Settings.defaultCooldown + 0.005

local function shove(sound: string, mine: boolean, strength: number)
	Sfx.play(ShoveSound.nameFor(sound, mine), nil, ShoveSound.options(strength, mine))
end

afterEach(function()
	Sfx.reset()
end)

describe("Shove sounds on the kit", function()
	it("never holds more than 8 voices, however many players shove", function()
		for i = 1, 6 do
			for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
				for _, mine in { true, false } do
					shove(sound, mine, i / 6)
				end
			end
			task.wait(GAP)
		end
		local total = 0
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			for _, mine in { true, false } do
				local name = ShoveSound.nameFor(sound, mine)
				local cap = SoundManifest.Defs[name].maxInstances or SoundManifest.Settings.defaultMaxInstances
				expect(Sfx.liveCount(name)).toBeLessThanOrEqual(cap)
				total += Sfx.liveCount(name)
			end
		end
		expect(total).toBeLessThanOrEqual(8)
		expect(Sfx.voiceCount()).toBe(total)
	end)

	it("keeps your own hit when a crowd's hits fill every voice", function()
		Sfx.setMaxVoicesOverride(3)
		shove(ShoveSound.HIT, true, 0)
		-- Four strangers' hits, fast, so your own 0.3 s bonk is still playing at the end.
		for _ = 1, 4 do
			task.wait(GAP)
			shove(ShoveSound.HIT, false, 1)
		end
		expect(Sfx.livePriorities(ShoveSound.HIT)).toEqual({ SoundManifest.Defs.ShoveHit.priority })
		expect(Sfx.liveCount(ShoveSound.nameFor(ShoveSound.HIT, false))).toBe(2)
		expect(Sfx.voiceCount()).toBe(3)
	end)

	it("takes a crowd's voice for your own hit when every voice is busy", function()
		Sfx.setMaxVoicesOverride(3)
		for _ = 1, 3 do
			shove(ShoveSound.HIT, false, 1)
			task.wait(GAP)
		end
		shove(ShoveSound.HIT, true, 0)
		expect(Sfx.liveCount(ShoveSound.HIT)).toBe(1)
		expect(Sfx.liveCount(ShoveSound.nameFor(ShoveSound.HIT, false))).toBe(2)
	end)
end)
