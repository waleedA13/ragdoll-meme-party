--!strict
-- The sound kit: buses, round-robin takes, cooldowns, instance caps, chokes and the voice cap.
-- Test defs use made-up ids that never load: an unloaded voice counts as busy for Settings.unloadedLength,
-- which is what these specs count. Whether a sound is heard is checked in Studio, not here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local function def(fields: { [string]: any }?): SoundManifest.SoundDef
	local d: { [string]: any } = {
		cooldown = 0,
		layers = { { ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" }, source = "test" } },
	}
	local extra: { [string]: any } = fields or {}
	for k, v in extra do
		d[k] = v
	end
	return d :: any
end

afterEach(function()
	Sfx.reset()
end)

describe("Sfx buses", function()
	it("builds Master with SFX, Music, UI and Ambience inside", function()
		local master = Sfx.setupBuses()
		expect(master.Parent).toBe(SoundService)
		for _, name in { "SFX", "Music", "UI", "Ambience" } do
			local bus = master:FindFirstChild(name)
			expect(bus).never.toBeNil()
			expect((bus :: Instance):IsA("SoundGroup")).toBe(true)
		end
	end)

	it("maps a 0..1 slider to base * value squared, clamped", function()
		Sfx.setBusVolume("SFX", 0.5)
		expect((Sfx.getBus("SFX") :: SoundGroup).Volume).toBeCloseTo(SoundManifest.BusBase.SFX * 0.25, 5)
		Sfx.setBusVolume("SFX", 3)
		expect((Sfx.getBus("SFX") :: SoundGroup).Volume).toBeCloseTo(SoundManifest.BusBase.SFX, 5)
		Sfx.setBusVolume("SFX", -1)
		expect((Sfx.getBus("SFX") :: SoundGroup).Volume).toBe(0)
	end)
end)

describe("Sfx.play", function()
	it("starts one voice per layer, on the def's bus", function()
		Sfx.register("Test", def())
		Sfx.play("Test")
		expect(Sfx.liveCount("Test")).toBe(1)
	end)

	it("skips placeholder ids and unknown names without starting anything", function()
		Sfx.register("Silent", def({ layers = { { ids = { SoundManifest.PLACEHOLDER } } } }))
		Sfx.play("Silent")
		Sfx.play("NoSuchSound")
		expect(Sfx.voiceCount()).toBe(0)
	end)

	it("ignores a second play inside the def's cooldown", function()
		Sfx.register("Test", def({ cooldown = 10 }))
		Sfx.play("Test")
		Sfx.play("Test")
		expect(Sfx.liveCount("Test")).toBe(1)
	end)

	it("cuts the oldest copies beyond maxInstances", function()
		Sfx.register("Test", def({ maxInstances = 2 }))
		for _ = 1, 4 do
			Sfx.play("Test")
		end
		expect(Sfx.liveCount("Test")).toBe(2)
	end)

	it("stops the previous copy of a choked sound", function()
		Sfx.register("Test", def({ choke = true, maxInstances = 10 }))
		Sfx.play("Test")
		Sfx.play("Test")
		expect(Sfx.liveCount("Test")).toBe(1)
	end)

	it("cancel stops what it started", function()
		Sfx.register("Test", def())
		local cancel = Sfx.play("Test")
		cancel()
		expect(Sfx.liveCount("Test")).toBe(0)
	end)

	-- A sound played at a part dies with it. A cancel that arrives later must not touch the dead voice:
	-- reparenting a destroyed Sound throws.
	it("cancel after the target part was destroyed does nothing", function()
		Sfx.register("Test", def())
		local part = Instance.new("Part")
		part.Anchored = true
		part.Parent = workspace
		local cancel = Sfx.play("Test", part)
		expect(Sfx.liveCount("Test")).toBe(1)
		part:Destroy()
		task.wait() -- Destroying may be deferred
		expect(Sfx.liveCount("Test")).toBe(0)
		expect(function()
			cancel()
		end).never.toThrow()
	end)

	it("stopAll frees every voice", function()
		Sfx.register("A", def())
		Sfx.register("B", def())
		Sfx.play("A")
		Sfx.play("B")
		Sfx.stopAll()
		expect(Sfx.liveCount("A") + Sfx.liveCount("B")).toBe(0)
	end)
end)

describe("Sfx voice cap", function()
	it("is 16 on touch and 24 otherwise", function()
		expect(Sfx.maxVoicesFor(Enum.PreferredInput.Touch)).toBe(SoundManifest.Settings.touchMaxVoices)
		expect(Sfx.maxVoicesFor(Enum.PreferredInput.KeyboardAndMouse)).toBe(SoundManifest.Settings.maxVoices)
		expect(Sfx.maxVoicesFor(Enum.PreferredInput.Gamepad)).toBe(SoundManifest.Settings.maxVoices)
	end)

	it("when full, steals a lower-priority voice and never a higher one", function()
		Sfx.setMaxVoicesOverride(2)
		Sfx.register("Low", def({ priority = 1, maxInstances = 10 }))
		Sfx.register("High", def({ priority = 5, maxInstances = 10 }))
		Sfx.play("Low")
		Sfx.play("Low")
		Sfx.play("High") -- steals a Low
		expect(Sfx.liveCount("High")).toBe(1)
		expect(Sfx.liveCount("Low")).toBe(1)
		Sfx.play("High") -- steals the other Low
		Sfx.play("Low") -- nothing at or below priority 1 left: dropped
		expect(Sfx.liveCount("High")).toBe(2)
		expect(Sfx.liveCount("Low")).toBe(0)
	end)
end)

describe("Sfx.nextTake", function()
	it("plays every take once before repeating, never the same take twice in a row", function()
		local layer: SoundManifest.Layer = { ids = { "a", "b", "c" } }
		local previous: string? = nil
		local seen: { [string]: number } = {}
		for i = 1, 30 do
			local id = Sfx.nextTake(layer) :: string
			expect(id).never.toBe(previous)
			previous = id
			seen[id] = (seen[id] or 0) + 1
			if i % 3 == 0 then
				expect(seen.a).toBe(i // 3)
				expect(seen.b).toBe(i // 3)
				expect(seen.c).toBe(i // 3)
			end
		end
	end)

	it("returns the only take, or nil for none", function()
		expect(Sfx.nextTake({ ids = { "a" } })).toBe("a")
		expect(Sfx.nextTake({ ids = {} })).toBeNil()
	end)
end)

describe("Sfx.preloadList", function()
	it("lists each real id once and skips placeholders", function()
		Sfx.register(
			"A",
			def({ layers = { { ids = { "rbxassetid://1", "rbxassetid://1", SoundManifest.PLACEHOLDER } } } })
		)
		expect(Sfx.preloadList({ "A" })).toEqual({ "rbxassetid://1" })
	end)

	-- PreloadAsync treats a bare id string as an image, so audio ids failed with "Asset type does not match
	-- requested type" and nothing was fetched (Studio check, #162). It needs Sound instances.
	it("hands PreloadAsync one Sound per real id, not id strings", function()
		Sfx.register(
			"A",
			def({ layers = { { ids = { "rbxassetid://1", "rbxassetid://2", SoundManifest.PLACEHOLDER } } } })
		)
		local sounds = Sfx.preloadSounds({ "A" })
		expect(#sounds).toBe(2)
		for i, s in sounds do
			expect(s:IsA("Sound")).toBe(true)
			expect(s.SoundId).toBe(`rbxassetid://{i}`)
			expect(s.Parent).toBeNil()
			s:Destroy()
		end
	end)
end)

describe("Sfx.bindToTrack", function()
	it("plays the mapped sound on a marker and stops listening after unbind", function()
		Sfx.register("Test", def({ maxInstances = 10 }))
		local marker = Instance.new("BindableEvent")
		local stopped = Instance.new("BindableEvent")
		local track: any = {
			Animation = nil,
			Stopped = stopped.Event,
			GetMarkerReachedSignal = function(_self: any, _name: string)
				return marker.Event
			end,
		}
		local unbind = Sfx.bindToTrack(track, { Hit = "Test" })
		marker:Fire("x")
		task.wait()
		expect(Sfx.liveCount("Test")).toBe(1)
		unbind()
		marker:Fire("x")
		task.wait()
		expect(Sfx.liveCount("Test")).toBe(1)
		marker:Destroy()
		stopped:Destroy()
	end)
end)
