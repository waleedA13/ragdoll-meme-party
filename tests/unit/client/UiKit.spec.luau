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

	it("outlines buttons with a thin half-transparent ink border for definition", function()
		local pieces: { GuiObject } = {
			UiKit.button("Play", root, "Play", "Primary", function() end),
			UiKit.tab("Hats", root, "Hats", false, function() end),
			UiKit.closeButton(root, function() end),
		}
		for _, piece in pieces do
			local stroke = piece:FindFirstChildOfClass("UIStroke") :: UIStroke
			expect(stroke).never.toBeNil()
			expect(stroke.ApplyStrokeMode).toBe(Enum.ApplyStrokeMode.Border)
			expect(stroke.Color).toEqual(UiKit.Colors.Ink)
			expect(stroke.Transparency > 0 and stroke.Transparency < 1).toBe(true)
		end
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

	it("writes prices with the Robux symbol and thousands separators", function()
		local robux = utf8.char(0xE002) -- Roblox's own Robux glyph, renders in any font
		expect(UiKit.ROBUX).toBe(robux)
		expect(UiKit.priceText(5)).toBe(`{robux} 5`)
		expect(UiKit.priceText(1500)).toBe(`{robux} 1,500`)
		expect(UiKit.priceText(1234567)).toBe(`{robux} 1,234,567`)
	end)

	it("puts the price on a price tag and the text on a badge", function()
		local tag = UiKit.priceTag(root, 25)
		expect((tag:FindFirstChildWhichIsA("TextLabel") :: TextLabel).Text).toBe(UiKit.priceText(25))
		local badge = UiKit.badge(root, "NEW")
		expect((badge:FindFirstChildWhichIsA("TextLabel") :: TextLabel).Text).toBe("NEW")
	end)

	it("greys out a disabled button so it can't be tapped, and restores it", function()
		local tab = UiKit.tab("Hats", root, "Hats", true, function() end)
		UiKit.setEnabled(tab, false)
		expect(tab.BackgroundColor3).toEqual(UiKit.Colors.Disabled)
		expect(tab.TextColor3).toEqual(UiKit.Colors.DisabledText)
		expect(tab.Interactable).toBe(false)
		expect(tab.AutoButtonColor).toBe(false)
		UiKit.setEnabled(tab, false) -- twice must not lose the real colours
		UiKit.setEnabled(tab, true)
		expect(tab.BackgroundColor3).toEqual(UiKit.Colors.Accent)
		expect(tab.TextColor3).toEqual(UiKit.Colors.Ink)
		expect(tab.Interactable).toBe(true)
		expect(tab.AutoButtonColor).toBe(true)
	end)

	it("keeps a tab grey when it's selected while disabled, and shows the new selection after", function()
		local tab = UiKit.tab("Hats", root, "Hats", true, function() end)
		UiKit.setEnabled(tab, false)
		UiKit.setTabSelected(tab, false)
		expect(tab.BackgroundColor3).toEqual(UiKit.Colors.Disabled)
		UiKit.setEnabled(tab, true)
		expect(tab.BackgroundColor3).toEqual(UiKit.Colors.PanelLight)
	end)

	it("shows a price the player can't afford in red-orange, and back", function()
		local tag = UiKit.priceTag(root, 25)
		local price = tag:FindFirstChildWhichIsA("TextLabel") :: TextLabel
		UiKit.setPriceAffordable(tag, false)
		expect(tag.BackgroundColor3).toEqual(UiKit.Colors.Panel)
		expect(price.TextColor3).toEqual(UiKit.Colors.Danger)
		UiKit.setPriceAffordable(tag, true)
		expect(tag.BackgroundColor3).toEqual(UiKit.Colors.Accent)
		expect(price.TextColor3).toEqual(UiKit.Colors.Ink)
	end)

	it("builds an icon button with a word under the icon, big enough to tap", function()
		local button = UiKit.iconButton("Shop", root, "rbxassetid://1", "Shop", function() end)
		local icon = button:FindFirstChildWhichIsA("ImageLabel") :: ImageLabel
		expect(icon.Image).toBe("rbxassetid://1")
		local word = button:FindFirstChild("Label") :: TextLabel
		expect(word.Text).toBe("Shop")
		expect(word.FontFace.Family).toBe(UiKit.FONT.Family)
		expect(minSize(button).X >= 64).toBe(true) -- room for the word at the 14 px minimum
		expect(minSize(button).Y >= 64).toBe(true)
		expect(button.BackgroundColor3).toEqual(UiKit.Colors.PanelLight)
	end)

	it("puts the price on a primary buy button", function()
		local buy = UiKit.priceButton(root, 1500, function() end)
		expect(buy.Text).toBe(UiKit.priceText(1500))
		expect(buy.BackgroundColor3).toEqual(UiKit.Colors.Accent)
		expect(minSize(buy).X >= UiKit.MIN_TOUCH).toBe(true)
	end)

	it("blurs the game behind an open menu and clears it again", function()
		local Lighting = game:GetService("Lighting")
		UiKit.setMenuBlur(true)
		local blur = Lighting:FindFirstChild("MenuBlur") :: BlurEffect
		expect(blur.Enabled).toBe(true)
		expect(blur.Size > 0).toBe(true)
		UiKit.setMenuBlur(true) -- a second menu reuses the same effect
		local count = 0
		for _, child in Lighting:GetChildren() do
			if child.Name == "MenuBlur" then
				count += 1
			end
		end
		expect(count).toBe(1)
		UiKit.setMenuBlur(false)
		expect(blur.Enabled).toBe(false)
		blur:Destroy()
	end)

	it("builds a rounded panel in the panel colour", function()
		local panel = UiKit.panel("Shop", root)
		expect(panel.BackgroundColor3).toEqual(UiKit.Colors.Panel)
		expect(panel:FindFirstChildOfClass("UICorner")).never.toBeNil()
	end)
end)
