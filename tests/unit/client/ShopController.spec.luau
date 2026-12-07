--!strict
-- The party shop (#142): a cart button opens it, the X or the cart closes it, and it shows the catalog.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopCatalog = require(ReplicatedStorage.Shared.Shop.ShopCatalog)
local ShopController = require(StarterPlayer.StarterPlayerScripts.Client.controllers.ShopController)
local UiKit = require(StarterPlayer.StarterPlayerScripts.Client.ui.UiKit)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local gui: ScreenGui
local shop: ShopController.Shop

beforeEach(function()
	gui = Instance.new("ScreenGui")
	shop = ShopController.build(gui)
end)

afterEach(function()
	shop.close()
	gui:Destroy()
	local blur = Lighting:FindFirstChild("MenuBlur")
	if blur then
		blur:Destroy()
	end
end)

local function texts(root: Instance): { [string]: boolean }
	local found = {}
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			found[d.Text] = true
		end
	end
	return found
end

describe("ShopController", function()
	it("puts a labelled cart button on screen, big enough to tap", function()
		expect(shop.cart:IsA("ImageButton")).toBe(true)
		expect(shop.cart.Image).toBe(ShopController.CART_IMAGE)
		expect(texts(shop.cart)["Shop"]).toBe(true)
		local size = shop.cart:FindFirstChildOfClass("UISizeConstraint") :: UISizeConstraint
		expect(size.MinSize.X >= UiKit.ICON_BUTTON_MIN).toBe(true)
	end)

	it("starts closed, opens with the menu blur and closes again", function()
		expect(shop.panel.Visible).toBe(false)
		shop.toggle()
		expect(shop.panel.Visible).toBe(true)
		expect((Lighting:FindFirstChild("MenuBlur") :: BlurEffect).Enabled).toBe(true)
		shop.toggle()
		expect(shop.panel.Visible).toBe(false)
		expect((Lighting:FindFirstChild("MenuBlur") :: BlurEffect).Enabled).toBe(false)
	end)

	it("has a close button in the top-right corner", function()
		local close = shop.panel:FindFirstChild("Close", true) :: TextButton
		expect(close).never.toBeNil()
		expect(close.Text).toBe("X")
		expect(close.Position.X.Scale > 0.8).toBe(true)
	end)

	it("shows every drop with its odds, and every offer with its price", function()
		local shown = texts(shop.panel)
		for _, drop in ShopCatalog.Featured.Drops do
			expect(shown[drop.Name]).toBe(true)
			expect(shown[ShopCatalog.percentText(drop.Percent)]).toBe(true)
		end
		for _, offer in ShopCatalog.Featured.Offers do
			expect(shown[UiKit.priceText(offer.Robux)]).toBe(true)
			expect(shown[offer.Tagline]).toBe(true)
		end
		expect(shown[UiKit.priceText(ShopCatalog.RankUp.Robux)]).toBe(true)
		expect(shown[ShopCatalog.Featured.Name]).toBe(true)
	end)

	it("tags the best-value offer, as the shops we studied do", function()
		local tagged = 0
		local best = ShopCatalog.bestValue(ShopCatalog.Featured.Offers)
		for _, offer in ShopCatalog.Featured.Offers do
			local badge = shop.panel:FindFirstChild(`Buy{offer.Name}Badge`, true)
			if offer == best then
				expect(badge).never.toBeNil()
				expect(texts(badge :: Instance)["BEST VALUE"]).toBe(true)
				tagged += 1
			else
				expect(badge).toBeNil()
			end
		end
		expect(tagged).toBe(1)
	end)

	it("hides the countdown once the event has ended", function()
		local timer = shop.panel:FindFirstChild("Timer", true) :: TextLabel
		shop.toggle()
		local ends = ShopCatalog.EVENT_ENDS
		expect(timer.Visible).toBe(ends ~= nil and os.time() < ends)
	end)

	it("shows no countdown while there's no real event end", function()
		local timer = shop.panel:FindFirstChild("Timer", true) :: TextLabel
		shop.toggle()
		if ShopCatalog.EVENT_ENDS == nil then
			expect(timer.Visible).toBe(false)
		end
	end)

	it("shows no round-reward progress until rounds grant rewards", function()
		local fill = shop.panel:FindFirstChild("Fill", true) :: Frame
		expect(fill.Size.X.Scale).toBe(0)
		local goal = (shop.panel:FindFirstChild("Goal", true) :: TextLabel).Text
		expect(goal:lower():find("soon", 1, true) ~= nil).toBe(true)
	end)

	it("fits big screens without scrolling", function()
		expect(ShopController.phoneScale(Vector2.new(1920, 1080))).toBeNil()
		expect(ShopController.phoneScale(Vector2.new(1366, 768))).toBeNil()
		shop.fit(Vector2.new(1920, 1080))
		local scroll = shop.panel:FindFirstChild("Scroll", true) :: ScrollingFrame -- lihfolk-ignore: findfirstchild-chain (a missing child should fail the spec)
		expect(scroll.ScrollingEnabled).toBe(false)
	end)

	it("scrolls on a Galaxy A06 so buy buttons stay at least 44 px", function()
		local a06 = Vector2.new(705, 280) -- the safe area the shop sees (CoreUISafeInsets), not the full screen
		local scale = ShopController.phoneScale(a06) :: number
		expect(scale).never.toBeNil()
		expect(scale * ShopController.BUY_HEIGHT >= UiKit.MIN_TOUCH).toBe(true)
		expect(scale * ShopController.DESIGN.X <= a06.X).toBe(true)
		shop.fit(a06)
		local scroll = shop.panel:FindFirstChild("Scroll", true) :: ScrollingFrame -- lihfolk-ignore: findfirstchild-chain (a missing child should fail the spec)
		expect(scroll.ScrollingEnabled).toBe(true)
		expect(scroll.CanvasSize.Y.Offset > a06.Y).toBe(true)
		-- The X stays pinned outside the scrolling body, so it never scrolls away.
		local close = shop.panel:FindFirstChild("Close", true) :: TextButton -- lihfolk-ignore: findfirstchild-chain (a missing child should fail the spec)
		expect(close:IsDescendantOf(scroll)).toBe(false)
	end)

	it("hides the cart while the phone layout is open, since the shop covers it (the X and B close it)", function()
		shop.open()
		shop.fit(Vector2.new(705, 280))
		expect(shop.cart.Visible).toBe(false)
		-- Resizing to the desktop layout while the shop stays open brings the cart back, and back again hides it.
		shop.fit(Vector2.new(1920, 1020))
		expect(shop.cart.Visible).toBe(true)
		shop.fit(Vector2.new(705, 280))
		expect(shop.cart.Visible).toBe(false)
		shop.close()
		expect(shop.cart.Visible).toBe(true)
		shop.open()
		shop.fit(Vector2.new(1920, 1020))
		expect(shop.cart.Visible).toBe(true)
	end)

	it("keeps every button at least the minimum touch size", function()
		for _, d in shop.panel:GetDescendants() do
			if d:IsA("GuiButton") then
				local size = d:FindFirstChildOfClass("UISizeConstraint")
				expect(size).never.toBeNil()
				expect((size :: UISizeConstraint).MinSize.Y >= UiKit.MIN_TOUCH).toBe(true)
			end
		end
	end)
end)
