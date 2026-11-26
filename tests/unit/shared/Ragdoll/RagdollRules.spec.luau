--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local RagdollRules = require(ReplicatedStorage.Shared.Ragdoll.RagdollRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local THRESHOLD = Config.Ragdoll.FallSpeedThreshold
local RECOVER = Config.Ragdoll.RecoverSeconds

describe("RagdollRules", function()
	describe("shouldRagdoll", function()
		it("ragdolls when hit, even without falling", function()
			expect(RagdollRules.shouldRagdoll(0, true)).toBe(true)
		end)

		it("does not ragdoll on a slow fall", function()
			expect(RagdollRules.shouldRagdoll(THRESHOLD - 1, false)).toBe(false)
		end)

		it("does not ragdoll at exactly the threshold", function()
			expect(RagdollRules.shouldRagdoll(THRESHOLD, false)).toBe(false)
		end)

		it("ragdolls on a fall faster than the threshold", function()
			expect(RagdollRules.shouldRagdoll(THRESHOLD + 1, false)).toBe(true)
		end)
	end)

	describe("shouldRecover", function()
		it("stays ragdolled before the recover time", function()
			expect(RagdollRules.shouldRecover(RECOVER - 0.1)).toBe(false)
		end)

		it("recovers once the recover time has passed", function()
			expect(RagdollRules.shouldRecover(RECOVER)).toBe(true)
			expect(RagdollRules.shouldRecover(RECOVER + 5)).toBe(true)
		end)
	end)

	describe("landingSpeed", function()
		it("returns the fall speed when a fast fall suddenly stops", function()
			expect(RagdollRules.landingSpeed(-80, -2)).toBe(80)
		end)

		it("returns 0 while still falling", function()
			expect(RagdollRules.landingSpeed(-80, -85)).toBe(0)
		end)

		it("returns 0 when moving up", function()
			expect(RagdollRules.landingSpeed(20, 0)).toBe(0)
		end)
	end)
end)

return nil
