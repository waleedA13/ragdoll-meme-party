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

	it("creates the Shove and ShoveFx RemoteEvents", function()
		local folder = ReplicatedStorage:FindFirstChild("Remotes")

		expect(Remotes.Shove.ClassName).toBe("RemoteEvent")
		expect(Remotes.Shove.Parent).toBe(folder)
		expect(Remotes.ShoveFx.ClassName).toBe("RemoteEvent")
		expect(Remotes.ShoveFx.Parent).toBe(folder)
	end)

	it("creates the PotatoExploded RemoteEvent", function()
		local folder = ReplicatedStorage:FindFirstChild("Remotes")

		expect(Remotes.PotatoExploded.ClassName).toBe("RemoteEvent")
		expect(Remotes.PotatoExploded.Parent).toBe(folder)
	end)

	it("creates the Tutorial RemoteEvent", function()
		local folder = ReplicatedStorage:FindFirstChild("Remotes")

		expect(Remotes.Tutorial.ClassName).toBe("RemoteEvent")
		expect(Remotes.Tutorial.Parent).toBe(folder)
	end)

	it("creates the BowlingStrike RemoteEvent", function()
		local folder = ReplicatedStorage:FindFirstChild("Remotes")

		expect(Remotes.BowlingStrike.ClassName).toBe("RemoteEvent")
		expect(Remotes.BowlingStrike.Parent).toBe(folder)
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

	it("errors clearly when something that isn't a RemoteEvent has a remote's name", function()
		local folder = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
		local real = folder:FindFirstChild("Knockback") :: RemoteEvent
		real.Name = "KnockbackSaved"
		local impostor = Instance.new("Folder")
		impostor.Name = "Knockback"
		impostor.Parent = folder
		-- A clone is a fresh module, so it looks the remotes up again.
		local fresh = (ReplicatedStorage.Shared :: any).Remotes:Clone()

		local ok, err = pcall(require, fresh)

		impostor:Destroy()
		real.Name = "Knockback"
		expect(ok).toBe(false)
		expect(tostring(err)).toMatch("Knockback is a Folder, not a RemoteEvent")
	end)
end)

return nil
