--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("Remotes", function()
	it("creates the Knockback RemoteEvent in ReplicatedStorage.Remotes", function()
		local folder = ReplicatedStorage:FindFirstChild("Remotes")

		expect(folder).never.toBeNil()
		expect(Remotes.Knockback.ClassName).toBe("RemoteEvent")
		expect(Remotes.Knockback.Parent).toBe(folder)
	end)

	it("creates each remote only once", function()
		local folder = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
		local count = 0
		for _, child in folder:GetChildren() do
			if child.Name == "Knockback" then
				count += 1
			end
		end

		expect(count).toBe(1)
	end)
end)

return nil
