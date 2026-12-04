--!strict
-- The UI kit (#140): every menu builds from these pieces, so they must keep our look and stay tappable.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiKit = require(StarterPlayer.StarterPlayerScripts.Client.ui.UiKit)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local root: Frame

beforeEach(function()
	root = Instance.new("Frame")
end)

afterEach(function()
	root:Destroy()
end)

local function minSize(object: GuiObject): Vector2
	local constraint = object:FindFirstChildOfClass("UISizeConstraint")
	return if constraint then constraint.MinSize else Vector2.zero
end

describe("UiKit", function()
	it("keeps every tappable piece at least the minimum touch size", function()
		local pieces: { GuiObject } = {
			UiKit.button("Play", root, "Play", "Primary", function() end),
			UiKit.button("Back", root, "Back", "Secondary", function() end),
			UiKit.tab("Hats", root, "Hats", false, function() end),
			UiKit.closeButton(root, function() end),
		}
		for _, piece in pieces do
			local size = minSize(piece)
			expect(size.X >= UiKit.MIN_TOUCH).toBe(true)
			expect(size.Y >= UiKit.MIN_TOUCH).toBe(true)
		end
		expect(UiKit.MIN_TOUCH >= 44).toBe(true)
	end)

	it("colours the primary button with the HUD yellow and the secondary one with the panel colour", function()
		expect(UiKit.button("A", root, "A", "Primary", function() end).BackgroundColor3).toEqual(UiKit.Colors.Accent)
		expect(UiKit.button("B", root, "B", "Secondary", function() end).BackgroundColor3).toEqual(
			UiKit.Colors.PanelLight
		)
	end)

	it("gives buttons a pressed state", function()
		expect(UiKit.button("A", root, "A", "Primary", function() end).AutoButtonColor).toBe(true)
	end)

	it("makes the close button the danger colour", function()
		expect(UiKit.closeButton(root, function() end).BackgroundColor3).toEqual(UiKit.Colors.Danger)
	end)

	it("writes labels in the HUD style: FredokaOne, white, dark stroke, readable on a phone", function()
		local label = UiKit.label("Title", root, 32)
		expect(label.FontFace.Family).toBe(Font.fromEnum(Enum.Font.FredokaOne).Family)
		expect(label.TextColor3).toEqual(UiKit.Colors.Text)
		local stroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke
		expect(stroke.Color).toEqual(UiKit.Colors.Ink)
		local limit = label:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
		expect(limit.MinTextSize >= 14).toBe(true)
		expect(limit.MaxTextSize).toBe(32)
	end)

	it("shows which tab is selected and can switch it", function()
		local tab = UiKit.tab("Hats", root, "Hats", true, function() end)
		expect(tab.BackgroundColor3).toEqual(UiKit.Colors.Accent)
		UiKit.setTabSelected(tab, false)
		expect(tab.BackgroundColor3).toEqual(UiKit.Colors.PanelLight)
	end)

	it("writes prices with thousands separators", function()
		expect(UiKit.priceText(5)).toBe("R$ 5")
		expect(UiKit.priceText(1500)).toBe("R$ 1,500")
		expect(UiKit.priceText(1234567)).toBe("R$ 1,234,567")
	end)

	it("puts the price on a price tag and the text on a badge", function()
		local tag = UiKit.priceTag(root, 25)
		expect((tag:FindFirstChildWhichIsA("TextLabel") :: TextLabel).Text).toBe("R$ 25")
		local badge = UiKit.badge(root, "NEW")
		expect((badge:FindFirstChildWhichIsA("TextLabel") :: TextLabel).Text).toBe("NEW")
	end)

	it("builds a rounded panel in the panel colour", function()
		local panel = UiKit.panel("Shop", root)
		expect(panel.BackgroundColor3).toEqual(UiKit.Colors.Panel)
		expect(panel:FindFirstChildOfClass("UICorner")).never.toBeNil()
	end)
end)
