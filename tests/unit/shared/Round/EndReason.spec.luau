--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local EndReason = require(ReplicatedStorage.Shared.Round.EndReason)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("EndReason", function()
	it("names the fixed reasons", function()
		expect(EndReason.TimeUp).toBe("TimeUp")
		expect(EndReason.Ended).toBe("Ended")
	end)

	describe("sanitize", function()
		it("keeps a short reason made of letters", function()
			expect(EndReason.sanitize("LastStanding")).toBe("LastStanding")
			expect(EndReason.sanitize("TimeUp")).toBe("TimeUp")
			expect(EndReason.sanitize("A")).toBe("A")
			expect(EndReason.sanitize(string.rep("a", 20))).toBe(string.rep("a", 20))
		end)

		it("turns an empty or too long reason into Ended", function()
			expect(EndReason.sanitize("")).toBe("Ended")
			expect(EndReason.sanitize(string.rep("a", 21))).toBe("Ended")
		end)

		it("turns anything but letters into Ended", function()
			for _, junk in { "Last Standing", "Last_Standing", "Round2", "<b>Hi</b>", "héllo", "Ended\n", "\0" } do
				expect(EndReason.sanitize(junk)).toBe("Ended")
			end
		end)

		it("turns a value that isn't a string into Ended", function()
			expect(EndReason.sanitize(nil)).toBe("Ended")
			for _, junk in { 5 :: any, 0 / 0, true, {}, Instance.new("Folder") } do
				expect(EndReason.sanitize(junk)).toBe("Ended")
			end
		end)
	end)
end)

return nil
