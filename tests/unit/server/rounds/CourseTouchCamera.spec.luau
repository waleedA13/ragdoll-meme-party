--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CourseTouchCamera = require(ServerScriptService.Server.rounds.CourseTouchCamera)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

-- Real Players can't be created in tests; the module only reads and writes DevTouchCameraMode.
local function makePlayer(mode: Enum.DevTouchCameraMovementMode): Player
	return ({ DevTouchCameraMode = mode } :: any) :: Player
end

afterEach(function()
	CourseTouchCamera.restore()
end)

describe("CourseTouchCamera", function()
	it("sets every round player's touch camera to Classic", function()
		local a = makePlayer(Enum.DevTouchCameraMovementMode.UserChoice)
		local b = makePlayer(Enum.DevTouchCameraMovementMode.Follow)

		CourseTouchCamera.lock({ a, b })

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Classic)
		expect(b.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Classic)
	end)

	it("puts back each player's own mode on restore", function()
		local a = makePlayer(Enum.DevTouchCameraMovementMode.UserChoice)
		local b = makePlayer(Enum.DevTouchCameraMovementMode.Orbital)
		CourseTouchCamera.lock({ a, b })

		CourseTouchCamera.restore()

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.UserChoice)
		expect(b.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Orbital)
	end)

	it("keeps the first saved mode when a player is locked again", function()
		local a = makePlayer(Enum.DevTouchCameraMovementMode.UserChoice)
		CourseTouchCamera.lock({ a })

		CourseTouchCamera.lock({ a })
		CourseTouchCamera.restore()

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.UserChoice)
	end)

	it("does not touch a player who was forgotten (left mid-round)", function()
		local a = makePlayer(Enum.DevTouchCameraMovementMode.UserChoice)
		CourseTouchCamera.lock({ a })

		CourseTouchCamera.forget(a)
		CourseTouchCamera.restore()

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Classic)
	end)

	it("restores only once", function()
		local a = makePlayer(Enum.DevTouchCameraMovementMode.UserChoice)
		CourseTouchCamera.lock({ a })
		CourseTouchCamera.restore()

		a.DevTouchCameraMode = Enum.DevTouchCameraMovementMode.Follow
		CourseTouchCamera.restore()

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Follow)
	end)
end)

return nil
