--!strict
-- The tutorial card (#163): a wordless icon card from the UI kit, a key chip, a glow on the step's target,
-- and a skip that needs a second tap.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local TutorialController = require(StarterPlayer.StarterPlayerScripts.Client.controllers.TutorialController)
local TutorialSteps = require(ReplicatedStorage.Shared.Tutorial.TutorialSteps)
local UiKit = require(StarterPlayer.StarterPlayerScripts.Client.ui.UiKit)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local SHOVE: TutorialSteps.Step =
	{ id = "shove", signal = "Shoved", icon = "S", phase = "Playing", keys = { Keyboard = "F", Gamepad = "R2" } }

local gui: ScreenGui
local skips: number
local card: TutorialController.Card

beforeEach(function()
	gui = Instance.new("ScreenGui")
	skips = 0
	card = TutorialController.build(gui, function()
		skips += 1
	end)
end)

afterEach(function()
	card.destroy()
	gui:Destroy()
end)

describe("TutorialController card", function()
	it("starts hidden, with a skip button at least the kit's touch size", function()
		expect(card.frame.Visible).toBe(false)
		local constraint = card.skip:FindFirstChildOfClass("UISizeConstraint")
		expect(constraint and constraint.MinSize.X >= UiKit.MIN_TOUCH).toBe(true)
	end)

	it("shows the step's icon, and the key chip only where there is a key", function()
		card.show(SHOVE, "Keyboard")
		expect(card.frame.Visible).toBe(true)
		expect(card.icon.Text).toBe("S")
		expect(card.key.Visible).toBe(true)
		expect(card.key.Text).toBe("F")
		card.show(SHOVE, "Touch")
		expect(card.key.Visible).toBe(false)
	end)

	it("hides again", function()
		card.show(SHOVE, "Keyboard")
		card.hide()
		expect(card.frame.Visible).toBe(false)
	end)

	it("skips only on a second tap", function()
		card.show(SHOVE, "Touch")
		card.pressSkip()
		expect(skips).toBe(0)
		card.pressSkip()
		expect(skips).toBe(1)
	end)
end)

describe("TutorialController glow", function()
	it("puts a ring in the signature yellow on the target, and removes it", function()
		local target = Instance.new("Frame")
		local ring = card.glow(target) :: Frame
		expect(ring.Parent).toBe(target)
		local stroke = ring:FindFirstChildOfClass("UIStroke")
		expect(stroke and stroke.Color).toEqual(UiKit.Colors.Accent)
		card.glow(nil)
		expect(ring.Parent).toBeNil()
		target:Destroy()
	end)
end)
