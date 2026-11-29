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

	describe("keepsJoint", function()
		-- The root joint ties the HumanoidRootPart to the body. Loose, the root part slides away on its own
		-- and the whole body snaps back to it on get-up (#14).
		it("keeps the root joint of every rig type", function()
			expect(RagdollRules.keepsJoint("Root")).toBe(true) -- R15 Motor6D and upgraded AnimationConstraint
			expect(RagdollRules.keepsJoint("RootJoint")).toBe(true) -- R6
		end)

		it("loosens every other joint", function()
			for _, name in { "Neck", "Waist", "LeftHip", "RightShoulder", "LeftWrist" } do
				expect(RagdollRules.keepsJoint(name)).toBe(false)
			end
		end)
	end)

	describe("trackFall", function()
		-- Feeds a list of vertical velocities (one per frame) and returns every landing speed reported.
		local function landings(velocities: { number }): { number }
			local peak = 0
			local found = {}
			for _, y in velocities do
				local landed
				peak, landed = RagdollRules.trackFall(peak, y)
				if landed > 0 then
					table.insert(found, landed)
				end
			end
			return found
		end

		it("reports the fastest fall speed once the character stops falling", function()
			-- What the server really sees on a hard landing: a smoothed slowdown over several frames.
			local found = landings({ -150, -170, -179, -171, -126, -57, -5, 14, 0 })

			expect(#found).toBe(1)
			expect(found[1]).toBe(179)
		end)

		it("reports nothing while still falling", function()
			expect(#landings({ -10, -40, -80, -120 })).toBe(0)
		end)

		it("reports nothing when standing or walking on flat ground", function()
			expect(#landings({ 0, 0.5, -0.3, 0, 1 })).toBe(0)
		end)

		it("starts fresh after each landing", function()
			local found = landings({ -100, 0, 0, -30, 0 })

			expect(#found).toBe(2)
			expect(found[1]).toBe(100)
			expect(found[2]).toBe(30)
		end)
	end)
end)

return nil
