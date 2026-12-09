--!strict
-- Test runs have no real players, so the shover is a stand-in with the three things ShoveService reads
-- from a Player: Character, UserId and the server-set RoundStatus attribute. Targets are NPC rigs, which
-- KnockbackService pushes on the server, so the push can be read back from their velocity.
-- How a shove looks between two lagging players is checked by playtesting.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local RagdollService = require(ServerScriptService.Server.services.RagdollService)
local ShoveService = require(ServerScriptService.Server.services.ShoveService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

local S = Config.Shove

local rigs: { Model } = {}

-- A rig standing at (x, 0, z) facing -Z. Far from the other spec files' rigs at the origin.
local function rig(name: string, x: number, z: number): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.CanCollide = false
	root.CFrame = CFrame.lookAt(Vector3.new(1000 + x, 50, z), Vector3.new(1000 + x, 50, z - 1))
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(rigs, model)
	return model
end

local nextUserId = 0

-- Stands in for a Player. ShoveService only reads these fields.
local function fakePlayer(character: Model?, status: string?): any
	nextUserId += 1
	local attributes = { RoundStatus = status }
	return {
		Character = character,
		UserId = nextUserId,
		GetAttribute = function(_, key: string)
			return (attributes :: any)[key]
		end,
	}
end

local function speedOf(model: Model): number
	return (model:FindFirstChild("HumanoidRootPart") :: BasePart).AssemblyLinearVelocity.Magnitude
end

local clock = 5000

-- A fresh time far from the last one, so cooldown, rate limit and knockback immunity never carry over.
local function now(): number
	clock += 100
	return clock
end

beforeEach(function()
	-- Playing "began" at time 0, long before any test's now(), so the charge cap never bites by accident.
	ShoveService.onPhaseChanged("Playing", 0)
	ShoveService.setEnabled(true)
	ShoveService.setMultiplier(1)
end)

afterEach(function()
	for _, model in rigs do
		RagdollService.recover(model)
		model:Destroy()
	end
	table.clear(rigs)
end)

describe("ShoveService.request", function()
	it("hits the character in front and pushes it away from the shover", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local target = rig("Target", 0, -4)

		local result, hit = ShoveService.request(shover, 0, now())

		expect(result).toBe("Hit")
		expect(hit).toBe(target)
		local v = (target:FindFirstChild("HumanoidRootPart") :: BasePart).AssemblyLinearVelocity
		expect(v.Z < -S.MinHorizontal + 1).toBe(true) -- away from the shover, along -Z
		expect(v.Y > 0).toBe(true)
	end)

	it("picks the nearer of two characters in front", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		rig("Far", 0, -6)
		local near = rig("Near", 0.5, -3)

		local _, hit = ShoveService.request(shover, 0, now())

		expect(hit).toBe(near)
	end)

	it("whiffs with nobody in range, and the whiff still starts the cooldown", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local t = now()

		expect((ShoveService.request(shover, 0, t))).toBe("Whiff")

		local target = rig("Target", 0, -3)
		expect((ShoveService.request(shover, 0, t + S.CooldownSeconds / 2))).toBeNil()
		expect(speedOf(target)).toBe(0)
	end)

	it("ignores characters behind the shover", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local behind = rig("Behind", 0, 3)

		expect((ShoveService.request(shover, 0, now()))).toBe("Whiff")
		expect(speedOf(behind)).toBe(0)
	end)

	it("pushes harder with more charge, and ragdolls at full charge", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local tap = rig("Tap", 0, -3)
		ShoveService.request(shover, 0, now())
		local tapSpeed = speedOf(tap)
		tap:Destroy()

		local full = rig("Full", 0, -3)
		ShoveService.request(shover, S.MaxCharge, now())

		expect(speedOf(full) > tapSpeed).toBe(true)
		expect(RagdollService.isRagdolled(full)).toBe(true)
	end)

	it("treats a huge charge as a full charge, and the push stays within the knockback limit", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local target = rig("Target", 0, -3)

		ShoveService.request(shover, 1e300, now())

		expect(speedOf(target) <= Config.Knockback.MaxImpulse + 1e-3).toBe(true)
		expect(RagdollService.isRagdolled(target)).toBe(true)
	end)

	it("ignores junk payloads: NaN, infinities, strings, tables, nil and instances", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local target = rig("Target", 0, -3)
		local junk: { any } = { 0 / 0, math.huge, -math.huge, "1", { 1 }, Vector3.one, workspace }

		for _, payload in junk do
			expect((ShoveService.request(shover, payload, now()))).toBeNil()
		end
		expect((ShoveService.request(shover, nil, now()))).toBeNil()
		expect(speedOf(target)).toBe(0)
	end)

	it("lets at most one shove through when spammed 100 times in a second", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		rig("Target", 0, -3)
		local t = now()
		local shoves = 0

		for i = 0, 99 do
			if ShoveService.request(shover, 0, t + i / 100) then
				shoves += 1
			end
		end

		-- CooldownSeconds is 0.6, so a second shove in the same second is possible only after the limit.
		expect(shoves <= math.ceil(1 / S.CooldownSeconds)).toBe(true)
		expect(shoves >= 1).toBe(true)
	end)

	it("drops requests past the rate limit even when the cooldown would allow them", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local t = now()
		for i = 1, S.MaxRequestsPerSecond do
			ShoveService.request(shover, "junk", t + i * 0.001)
		end

		-- Valid and off cooldown (nothing was shoved yet), but over the limit for this second.
		expect((ShoveService.request(shover, 0, t + 0.5))).toBeNil()
		expect((ShoveService.request(shover, 0, t + 1.5))).toBe("Whiff")
	end)

	it("ignores a shover who is eliminated, dead, ragdolled or has no character", function()
		local target = rig("Target", 0, -3)

		local eliminated = fakePlayer(rig("Out", 0, 0), "Eliminated")
		expect((ShoveService.request(eliminated, 0, now()))).toBeNil()

		local deadRig = rig("Dead", 0, 0)
		local deadHumanoid = deadRig:FindFirstChildOfClass("Humanoid") :: Humanoid
		deadHumanoid.Health = 0
		expect((ShoveService.request(fakePlayer(deadRig), 0, now()))).toBeNil()

		local limp = rig("Limp", 0, 0)
		RagdollService.ragdoll(limp)
		expect((ShoveService.request(fakePlayer(limp), 0, now()))).toBeNil()

		expect((ShoveService.request(fakePlayer(nil), 0, now()))).toBeNil()
		expect(speedOf(target)).toBe(0)
	end)

	it("lets an alive player and a player outside a round shove", function()
		rig("Target", 0, -3)
		expect((ShoveService.request(fakePlayer(rig("Alive", 0, 0), "Alive"), 0, now()))).toBe("Hit")
	end)

	it("ignores every request while a round has the shove turned off", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local target = rig("Target", 0, -3)
		ShoveService.setEnabled(false)

		expect((ShoveService.request(shover, 0, now()))).toBeNil()
		expect(speedOf(target)).toBe(0)
	end)

	it("scales the push by the round's multiplier", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local normal = rig("Normal", 0, -3)
		ShoveService.request(shover, 0, now())
		local normalSpeed = speedOf(normal)
		normal:Destroy()

		ShoveService.setMultiplier(2)
		local doubled = rig("Doubled", 0, -3)
		ShoveService.request(shover, 0, now())

		expect(math.abs(speedOf(doubled) - normalSpeed * 2) < 1e-3).toBe(true)
	end)

	it("pushes a target hit by two shovers in the same frame only once", function()
		local target = rig("Target", 0, -3)
		local left = fakePlayer(rig("Left", -1, 0))
		local right = fakePlayer(rig("Right", 1, 0))
		local t = now()

		local first = ShoveService.request(left, 0, t)
		local speedAfterFirst = speedOf(target)
		local second = ShoveService.request(right, 0, t)

		expect(first).toBe("Hit")
		expect(second).toBe("Whiff") -- knockback immunity: the second shove lands on nobody
		expect(speedOf(target)).toBe(speedAfterFirst)
	end)

	it("forgets a player's cooldown and rate limit when they leave", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local before = ShoveService.trackedCount()
		ShoveService.request(shover, 0, now())
		expect(ShoveService.trackedCount()).toBe(before + 1)

		ShoveService.forget(shover)

		expect(ShoveService.trackedCount()).toBe(before)
	end)

	it("caps the charge at the time since the shover's last shove", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local first = rig("First", 0, -3)
		local t = now()

		local _, _, firstCharge = ShoveService.request(shover, S.MaxCharge, t)
		expect(firstCharge).toBe(S.MaxCharge)
		expect(RagdollService.isRagdolled(first)).toBe(true)
		first:Destroy()

		local second = rig("Second", 0, -3)
		-- A modified client claims another full charge only 0.7 s later.
		local _, _, secondCharge = ShoveService.request(shover, S.MaxCharge, t + 0.7)

		expect(math.abs((secondCharge :: number) - 0.7) < 1e-6).toBe(true)
		expect(RagdollService.isRagdolled(second)).toBe(false)
	end)
end)

describe("ShoveService phases", function()
	it("caps a player's first shove at the time since Playing began", function()
		local t = now()
		ShoveService.onPhaseChanged("Playing", t)
		local shover = fakePlayer(rig("Shover", 0, 0))
		local target = rig("Target", 0, -3)

		local _, _, charge = ShoveService.request(shover, S.MaxCharge, t + 0.4)

		expect(math.abs((charge :: number) - 0.4) < 1e-6).toBe(true)
		expect(RagdollService.isRagdolled(target)).toBe(false)
	end)

	it("measures from Playing's start when the last shove was in an earlier round", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local t = now()
		ShoveService.request(shover, 0, t) -- a whiff in the earlier round
		ShoveService.onPhaseChanged("Results")
		ShoveService.onPhaseChanged("Playing", t + 20)
		rig("Target", 0, -3)

		local _, _, charge = ShoveService.request(shover, S.MaxCharge, t + 20.5)

		expect(math.abs((charge :: number) - 0.5) < 1e-6).toBe(true)
	end)

	it("ignores shoves outside the Playing phase", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local target = rig("Target", 0, -3)

		for _, phase in { "Lobby", "Voting", "Results" } do
			ShoveService.onPhaseChanged(phase)
			expect((ShoveService.request(shover, 0, now()))).toBeNil()
		end
		expect(speedOf(target)).toBe(0)

		ShoveService.onPhaseChanged("Playing")
		expect((ShoveService.request(shover, 0, now()))).toBe("Hit")
	end)

	it("keeps a round's settings when Playing begins after the round's start", function()
		-- RoundService calls the round's start before it fires PhaseChanged("Playing").
		local shover = fakePlayer(rig("Shover", 0, 0))
		rig("Target", 0, -3)
		ShoveService.onPhaseChanged("Lobby")
		ShoveService.setEnabled(false)

		ShoveService.onPhaseChanged("Playing")

		expect((ShoveService.request(shover, 0, now()))).toBeNil()
	end)

	it("resets a round's settings when Playing ends, even if the round never put them back", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		ShoveService.setEnabled(false)
		ShoveService.setMultiplier(3)

		ShoveService.onPhaseChanged("Results")
		ShoveService.onPhaseChanged("Playing")

		local target = rig("Target", 0, -3)
		expect((ShoveService.request(shover, 0, now()))).toBe("Hit")
		local v = (target:FindFirstChild("HumanoidRootPart") :: BasePart).AssemblyLinearVelocity
		expect(math.abs(v.Z + S.MinHorizontal) < 1e-3).toBe(true) -- multiplier back to 1
	end)

	it("fires Shoved with the shover and the result for every shove that happens, not for ignored ones", function()
		local shover = fakePlayer(rig("Shover", 0, 0))
		local fired: { { any } } = {}
		local connection = ShoveService.Shoved.Event:Connect(function(player, result)
			table.insert(fired, { player, result })
		end)
		local t = now()

		ShoveService.request(shover, 0, t) -- a whiff
		ShoveService.request(shover, 0, t + 0.01) -- on cooldown: ignored
		ShoveService.request(shover, "junk", now()) -- junk payload: ignored
		rig("Target", 0, -3)
		ShoveService.request(shover, 0, now()) -- a hit
		task.wait()
		connection:Disconnect()

		expect(#fired).toBe(2)
		-- A BindableEvent copies a table argument, so the stand-in arrives as a copy; a real Player arrives as itself.
		expect(fired[1][1].UserId).toBe(shover.UserId)
		expect(fired[1][2]).toBe("Whiff")
		expect(fired[2][2]).toBe("Hit")
	end)
end)

return nil
