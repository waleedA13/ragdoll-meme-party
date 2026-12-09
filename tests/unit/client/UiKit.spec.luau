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

	it("outlines buttons with a solid ink border, like a sticker", function()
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
			expect(stroke.Transparency).toBe(0)
			expect(stroke.Thickness >= 3).toBe(true)
		end
	end)

	it("draws buttons as a slab: a lit face on a darker lip, with a pressed state", function()
		local button = UiKit.button("A", root, "A", "Primary", function() end)
		expect(button.AutoButtonColor).toBe(true)
		local slab = button:FindFirstChild("Slab") :: UIGradient
		expect(slab.Enabled).toBe(true)
		local keys = slab.Color.Keypoints
		expect(keys[1].Value).toEqual(Color3.new(1, 1, 1)) -- the face starts at the button's own colour
		expect(keys[#keys].Value.R < 0.7).toBe(true) -- the lip is clearly darker
		local padding = button:FindFirstChildOfClass("UIPadding") :: UIPadding
		expect(padding.PaddingBottom.Scale >= UiKit.LIP).toBe(true) -- text sits on the face, not the lip
	end)

	it("flattens a disabled button: no lip means it can't be pressed", function()
		local button = UiKit.button("A", root, "A", "Primary", function() end)
		UiKit.setEnabled(button, false)
		expect((button:FindFirstChild("Slab") :: UIGradient).Enabled).toBe(false)
		UiKit.setEnabled(button, true)
		expect((button:FindFirstChild("Slab") :: UIGradient).Enabled).toBe(true)
	end)

	it("plays only Roblox's own first-party UI sounds", function()
		for _, name in { "Click", "Open", "Close" } do
			expect(UiKit.Sounds[name]).toMatch("^rbxassetid://%d+$")
		end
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
		expect(stroke.LineJoinMode).toBe(Enum.LineJoinMode.Bevel) -- Round fills the holes in O and 0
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

	it("builds a round action button: a slab in its own colour with an ink-stroked glyph, at least 64 px", function()
		local white = Color3.new(1, 1, 1)
		local action = UiKit.actionButton("Shove", root, "✋", white)
		expect(action.BackgroundColor3).toEqual(white)
		expect(action.Text).toBe("")
		expect(action.AutoButtonColor).toBe(true)
		expect(action.AnchorPoint).toEqual(Vector2.new(0.5, 0.5)) -- grows from its centre while charging
		expect((action:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius).toEqual(UDim.new(0.5, 0)) -- lihfolk-ignore: findfirstchild-chain (a missing piece should fail the spec)
		expect(action:FindFirstChildOfClass("UIAspectRatioConstraint")).never.toBeNil()
		expect(minSize(action).X >= UiKit.ICON_BUTTON_MIN).toBe(true)
		expect(minSize(action).Y >= UiKit.ICON_BUTTON_MIN).toBe(true)
		local border = action:FindFirstChildOfClass("UIStroke") :: UIStroke
		expect(border.ApplyStrokeMode).toBe(Enum.ApplyStrokeMode.Border)
		expect(border.Color).toEqual(UiKit.Colors.Ink)
		expect(border.Thickness >= UiKit.OUTLINE).toBe(true)
		expect((action:FindFirstChild("Slab") :: UIGradient).Enabled).toBe(true) -- lihfolk-ignore: findfirstchild-chain (a missing piece should fail the spec)
		local glyph = action:FindFirstChild("Glyph") :: TextLabel
		expect(glyph.Text).toBe("✋")
		local stroke = glyph:FindFirstChildOfClass("UIStroke") :: UIStroke
		expect(stroke.Color).toEqual(UiKit.Colors.Ink)
		expect(stroke.LineJoinMode).toBe(Enum.LineJoinMode.Bevel)
	end)

	it("lifts a held action button's face when it's hidden mid-hold (ragdolled, knocked out)", function()
		local action = UiKit.actionButton("Shove", root, "✋", Color3.new(1, 1, 1))
		local slab = action:FindFirstChild("Slab") :: UIGradient -- lihfolk-ignore: findfirstchild-chain (a missing piece should fail the spec)
		slab.Offset = Vector2.new(0, 0.12) -- pressed, and the button never gets its own InputEnded
		action.Visible = false
		task.wait() -- property signals can be deferred
		expect(slab.Offset).toEqual(Vector2.zero)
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

describe("UiKit sounds", function()
	-- One UI bus: the kit's sounds sit on the SFX kit's Master.UI, so the UI and Master sliders reach them.
	it("plays on the SFX kit's UI bus", function()
		local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx) :: any
		expect(UiKit.soundBus()).toBe(Sfx.getBus("UI"))
	end)
end)
