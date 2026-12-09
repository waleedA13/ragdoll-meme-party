--!strict
-- The tutorial card (#163): a wordless icon card from the UI kit, a tick badge drawn as a shape, a glow on the
-- step's target, and a skip that needs a second tap.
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

	it("shows the step's icon, with no tick badge", function()
		card.show(SHOVE, "Touch")
		expect(card.frame.Visible).toBe(true)
		expect(card.icon.Text).toBe("S")
		expect(card.badge.Visible).toBe(false)
	end)

	it("shows the key chip only where there is a key, and never in the goal yellow (the shove is white)", function()
		card.show(SHOVE, "Keyboard")
		expect(card.key.Visible).toBe(true)
		expect(card.key.Text).toBe("F")
		expect(card.key.BackgroundColor3).never.toEqual(UiKit.Colors.Accent)
		card.show(SHOVE, "Touch")
		expect(card.key.Visible).toBe(false)
	end)

	it("hides with a short exit, and a show during the exit wins", function()
		card.show(SHOVE, "Touch")
		card.hide()
		task.wait(0.3)
		expect(card.frame.Visible).toBe(false)
		card.show(SHOVE, "Touch")
		card.hide()
		card.show(SHOVE, "Touch")
		task.wait(0.3)
		expect(card.frame.Visible).toBe(true)
	end)

	it("skips only on a second tap", function()
		card.show(SHOVE, "Touch")
		card.pressSkip()
		expect(skips).toBe(0)
		card.pressSkip()
		expect(skips).toBe(1)
	end)
end)

describe("TutorialController reward beat", function()
	it("keeps the done step's own icon and adds a tick badge drawn as shapes in the kit's colours", function()
		card.show(SHOVE, "Touch")
		card.celebrate({ icon = "R", final = false, holdSeconds = 0.8, popScale = 1.35 })
		expect(card.icon.Text).toBe("R")
		expect(card.badge.Visible).toBe(true)
		expect(card.badge.BackgroundColor3).toEqual(UiKit.Colors.Accent)
		expect(card.badge:FindFirstChildWhichIsA("TextLabel")).toBeNil() -- a glyph could draw as an emoji
		local strokes = 0
		for _, child in card.badge:GetChildren() do
			if child:IsA("Frame") then
				strokes += 1
				expect(child.BackgroundColor3).toEqual(UiKit.Colors.Ink)
			end
		end
		expect(strokes).toBe(2)
	end)

	it("hides the badge again when the next step shows", function()
		card.celebrate({ icon = "R", final = false, holdSeconds = 0.8, popScale = 1.35 })
		card.show(SHOVE, "Touch")
		expect(card.badge.Visible).toBe(false)
	end)
end)

describe("TutorialController glow", function()
	it("puts a ring on the target, and removes it", function()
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
