--!strict
-- The party shop (#142): a cart button on the left opens a loud, chunky shop (title banner with a
-- countdown, a featured mystery crate with its odds, price buttons, a rank-up strip). Display only: the
-- buy buttons say "Coming soon!" until the backend adds products. Mock-up: Figma "RMP Party Shop (I-142)".
-- Every element is placed on a DESIGN-sized canvas (the Figma frame) in Scale, so it keeps its layout on
-- any screen; outlines scale with it. Shop colours live here, not in the kit: they're the shop's own style.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ShopCatalog = require(ReplicatedStorage.Shared.Shop.ShopCatalog)
local UiKit = require(script.Parent.Parent.ui.UiKit)

export type Shop = {
	cart: ImageButton,
	panel: Frame,
	open: () -> (),
	close: () -> (),
	toggle: () -> (),
	fit: (screen: Vector2) -> (),
}

local ShopController = {}

ShopController.CART_IMAGE = "rbxassetid://121453771058187" -- drawn in the Figma file above, our own art

local DESIGN = Vector2.new(1090, 690)
local INK = Color3.fromRGB(27, 18, 48)
local YELLOW = Color3.fromRGB(255, 228, 92)
local CLOSE_ACTION = "CloseShop"
local BUY_HEIGHT = 70 -- design px of a buy button
local SECONDARY_MIN_SCALE = 0.75 -- below this the small sub-lines would drop under 14 px, so they hide
local FIT = 0.96 -- share of the safe area the fitted shop fills
local SCROLLBAR = 8 -- px
local TOUCH_SCALE = (UiKit.MIN_TOUCH + 1) / BUY_HEIGHT -- a px of slack so rounding never draws 43

ShopController.DESIGN = DESIGN
ShopController.BUY_HEIGHT = BUY_HEIGHT

-- Phone layout (#142): when the fitted shop would draw buy buttons under 44 px (a Galaxy A06), it
-- fills the width at touch size and scrolls instead. Returns that scale, or nil when the shop fits.
function ShopController.phoneScale(screen: Vector2): number?
	local fit = math.min(screen.X * FIT / DESIGN.X, screen.Y * FIT / DESIGN.Y)
	local wide = math.min((screen.X - SCROLLBAR) / DESIGN.X, TOUCH_SCALE)
	if fit * BUY_HEIGHT >= UiKit.MIN_TOUCH or wide <= fit then
		return nil
	end
	return wide
end

local function rgb(hex: string): Color3
	return Color3.fromHex(hex)
end

local function gradient(parent: GuiObject, colors: { string }, rotation: number)
	local keys = {}
	for i, hex in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), rgb(hex)))
	end
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(keys)
	g.Rotation = rotation
	g.Parent = parent
	parent.BackgroundColor3 = Color3.new(1, 1, 1)
end

function ShopController.build(screenGui: ScreenGui): Shop
	local strokes: { { stroke: UIStroke, px: number } } = {}
	local secondary: { GuiObject } = {}

	local function outline(object: GuiObject, px: number, mode: Enum.ApplyStrokeMode?)
		local stroke = object:FindFirstChildOfClass("UIStroke")
		if not stroke or mode == Enum.ApplyStrokeMode.Contextual then
			stroke = Instance.new("UIStroke")
		end
		local s = stroke :: UIStroke
		s.ApplyStrokeMode = mode or Enum.ApplyStrokeMode.Border
		s.Color = INK
		s.Transparency = 0
		s.Parent = object
		table.insert(strokes, { stroke = s, px = px })
	end

	local function place(object: GuiObject, x: number, y: number, w: number, h: number, rotation: number?)
		object.Position = UDim2.fromScale(x / DESIGN.X, y / DESIGN.Y)
		object.Size = UDim2.fromScale(w / DESIGN.X, h / DESIGN.Y)
		object.AnchorPoint = Vector2.zero
		object.Rotation = rotation or 0
	end

	local function corner(object: GuiObject, px: number)
		local c = object:FindFirstChildOfClass("UICorner") or Instance.new("UICorner");
		(c :: UICorner).CornerRadius = UDim.new(px / 100, 0) -- px as a share of a 100-px-tall box
		c.Parent = object
	end

	local function box(parent: Instance, name: string, colors: { string }, rotation: number, radius: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		gradient(f, colors, rotation)
		corner(f, radius)
		f.Parent = parent
		return f
	end

	local function words(parent: Instance, name: string, text: string, color: Color3, strokePx: number): TextLabel
		local label = UiKit.label(name, parent, 100)
		label.Text = text
		label.TextColor3 = color
		local stroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke
		if strokePx > 0 then
			table.insert(strokes, { stroke = stroke, px = strokePx })
		else
			stroke.Enabled = false
		end
		return label
	end

	local panel = Instance.new("Frame")
	panel.Name = "Shop"
	panel.BackgroundTransparency = 1
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(FIT, FIT)
	panel.Visible = false
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = DESIGN.X / DESIGN.Y
	ratio.Parent = panel
	local pop = Instance.new("UIScale")
	pop.Parent = panel
	-- The body scrolls only in the phone layout; the X stays outside it so it never scrolls away.
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Scroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = SCROLLBAR
	scroll.ScrollBarImageColor3 = INK
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingEnabled = false
	scroll.Active = false -- desktop: clicks outside the buttons fall through, as before
	scroll.Selectable = false
	scroll.Parent = panel
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 1)
	content.Parent = scroll

	-- Header banner
	local header = box(content, "Header", { "#7B3FF2", "#B04BF0" }, 0, 20)
	place(header, 50, 39, 960, 150)
	outline(header, 6)
	local title = words(content, "Title", "Party Shop!", Color3.new(1, 1, 1), 7)
	place(title, 110, 0, 430, 84, 3)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local timer = words(content, "Timer", "", YELLOW, 5)
	place(timer, 90, 122, 250, 46)
	timer.TextXAlignment = Enum.TextXAlignment.Left
	-- Nothing tracks round wins yet, so the bar stays empty and says so instead of showing made-up progress.
	place(words(content, "Goal", "Round Rewards Coming Soon!", Color3.new(1, 1, 1), 4), 350, 76, 420, 44)
	local goalHint = words(content, "GoalHint", "Winning rounds will earn party crates.", rgb("#F3E6FF"), 0)
	place(goalHint, 340, 121, 440, 24)
	table.insert(secondary, goalHint)
	local bar = box(content, "Progress", { "#1B1230", "#1B1230" }, 0, 50)
	place(bar, 90, 163, 680, 16)
	local fill = box(bar, "Fill", { "#FFE45C", "#FF9F1C" }, 0, 50)
	fill.Size = UDim2.fromScale(0, 1)
	-- "♛" draws as nothing in Roblox (checked in Studio); "?" and "★" render.
	for i, reward in { { "?", "x1", "#7B3FF2" }, { "★", "x3", "#7B3FF2" }, { "★", "x5", "#F5A10C" } } do
		local tile = box(content, "Reward" .. i, { "#FFFFFF", "#FFFFFF" }, 0, 20)
		place(tile, 790 + (i - 1) * 76, 63, 62, 72)
		outline(tile, 4)
		local glyph = words(tile, "Glyph", reward[1], rgb(reward[3]), 0)
		glyph.Size = UDim2.fromScale(1, 0.62)
		local count = words(tile, "Count", reward[2], INK, 0)
		count.Position = UDim2.fromScale(0.45, 0.62)
		count.Size = UDim2.fromScale(0.5, 0.34)
	end

	-- Featured crate card
	local card = box(content, "Featured", { "#FFD84A", "#FF6FB5", "#3EC7F2", "#8D5CF6" }, 0, 10)
	place(card, 50, 235, 960, 300)
	outline(card, 6)
	local pill = box(content, "BrandNew", { "#FFFFFF", "#FFFFFF" }, 0, 50)
	place(pill, 420, 213, 220, 48)
	outline(pill, 5)
	local pillText = words(pill, "Text", "Brand New!", INK, 0)
	pillText.AnchorPoint = Vector2.new(0.5, 0.5)
	pillText.Position = UDim2.fromScale(0.5, 0.5)
	pillText.Size = UDim2.fromScale(0.84, 0.8)
	place(words(content, "New", "NEW!", YELLOW, 5), 66, 252, 140, 52, 10)
	local crate = box(content, "Crate", { "#C07A3A", "#8A4E22" }, 90, 12)
	place(crate, 90, 318, 180, 166, -6)
	outline(crate, 6)
	local band = box(crate, "Band", { "#FFD84A", "#FFD84A" }, 0, 0)
	band.Position = UDim2.fromScale(0, 0.4)
	band.Size = UDim2.fromScale(1, 0.18)
	words(crate, "Mark", "?", Color3.new(1, 1, 1), 7).Size = UDim2.fromScale(1, 1)
	place(words(content, "CrateName", ShopCatalog.Featured.Name, Color3.new(1, 1, 1), 6), 300, 254, 620, 66)
	place(words(content, "CrateTagline", ShopCatalog.Featured.Tagline, INK, 0), 300, 321, 620, 32)
	local tileColors = {
		{ "#FFF1A8", "#FFD84A" },
		{ "#C8F4FF", "#3EC7F2" },
		{ "#FFD0E6", "#FF6FB5" },
		{ "#FFF7C2", "#F5C518" },
		{ "#E3D4FF", "#8D5CF6" },
		{ "#5B21B6", "#2E1065" },
	}
	for i, drop in ShopCatalog.Featured.Drops do
		local tile = box(content, "Drop" .. i, tileColors[(i - 1) % #tileColors + 1], 90, 18)
		place(tile, 300 + (i - 1) * 104, 363, 92, 92)
		outline(tile, 4)
		local name = words(tile, "Name", drop.Name, if i == #tileColors then Color3.new(1, 1, 1) else INK, 0)
		name.Position = UDim2.fromScale(0.05, 0.06)
		name.Size = UDim2.fromScale(0.9, 0.46)
		name.TextWrapped = true
		-- shortcut: drop names may shrink to 11 px on small phones (below the kit's 14); fine while they're
		-- placeholders, give the tiles item icons when the Week 3 items exist.
		local nameLimit = name:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
		nameLimit.MinTextSize = 11
		local percent = words(tile, "Percent", ShopCatalog.percentText(drop.Percent), Color3.new(1, 1, 1), 4)
		percent.Position = UDim2.fromScale(0, 0.56)
		percent.Size = UDim2.fromScale(1, 0.36)
	end

	-- Green Robux buttons with a hard ink shadow. Display only for now.
	local function buyButton(parent: Instance, name: string, robux: number, x: number, y: number, w: number, h: number)
		local shadow = box(parent, name .. "Shadow", { "#1B1230", "#1B1230" }, 0, 26)
		place(shadow, x, y + 6, w, h)
		local price = UiKit.priceText(robux)
		local button = UiKit.priceButton(parent, robux, function() end)
		button.Name = name
		button.BackgroundColor3 = rgb("#6EE04A") -- the kit's slab lights the top and adds the lip
		corner(button, 26)
		place(button, x, y, w, h)
		button.TextColor3 = Color3.new(1, 1, 1)
		outline(button, 5)
		outline(button, 4, Enum.ApplyStrokeMode.Contextual)
		local limit = button:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
		limit.MaxTextSize = 100
		button.Activated:Connect(function()
			button.Text = "Coming soon!"
			task.delay(1.5, function()
				button.Text = price
			end)
		end)
		return button
	end
	local offerSlots = { { 80, 300 }, { 400, 230 }, { 650, 170 }, { 840, 150 } }
	local bestValue = ShopCatalog.bestValue(ShopCatalog.Featured.Offers)
	for i, offer in ShopCatalog.Featured.Offers do
		local slot = offerSlots[i]
		local isBest = offer == bestValue
		if slot then
			-- The best deal's tag sits on its button's top-right, so its tagline moves left out of the way.
			local taglineWidth = if isBest then slot[2] - 140 else slot[2]
			place(words(content, offer.Name .. "Tagline", offer.Tagline, YELLOW, 3), slot[1], 452, taglineWidth, 32)
			buyButton(content, "Buy" .. offer.Name, offer.Robux, slot[1], 485, slot[2], 70)
			if isBest then
				-- A tilted red tag on the best deal (99 Nights' diamond shop; Roblox's UI guide).
				local badge = UiKit.badge(content, "BEST VALUE")
				badge.Name = `Buy{offer.Name}Badge`
				place(badge, slot[1] + slot[2] - 120, 456, 150, 38, 8)
				outline(badge, 4)
			end
		end
	end

	-- Rank-up strip
	local strip = box(content, "RankStrip", { "#3EC7F2", "#8D5CF6", "#FF6FB5" }, 0, 30)
	place(strip, 70, 585, 920, 96)
	outline(strip, 6)
	local watch = box(content, "Stopwatch", { "#FFE45C", "#FF9F1C" }, 90, 50)
	place(watch, 20, 569, 120, 120)
	outline(watch, 6)
	local face = box(watch, "Face", { "#3EC7F2", "#3EC7F2" }, 0, 50)
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.fromScale(0.7, 0.7)
	outline(face, 5)
	local hand = Instance.new("Frame")
	hand.Name = "Hand"
	hand.BackgroundColor3 = INK
	hand.AnchorPoint = Vector2.new(0.5, 1)
	hand.Position = UDim2.fromScale(0.5, 0.5)
	hand.Size = UDim2.fromScale(0.1, 0.36)
	hand.Parent = face
	place(words(content, "RankTitle", "Win Rounds!", Color3.new(1, 1, 1), 5), 210, 595, 300, 44)
	local rankHint = words(content, "RankHint", "Earn rewards and climb the ranks!", YELLOW, 3)
	place(rankHint, 210, 641, 360, 28)
	rankHint.TextXAlignment = Enum.TextXAlignment.Left
	table.insert(secondary, rankHint)
	local rank = box(content, "RankUp", { "#FFFFFF", "#F1EAFF" }, 90, 22)
	place(rank, 590, 597, 210, 72)
	outline(rank, 4)
	local rankName = words(rank, "Name", ShopCatalog.RankUp.Name, INK, 0)
	rankName.Size = UDim2.fromScale(1, 0.55)
	local rankLine = words(rank, "Line", ShopCatalog.RankUp.Tagline, rgb("#3B2D5C"), 0)
	rankLine.Position = UDim2.fromScale(0.05, 0.55)
	rankLine.Size = UDim2.fromScale(0.9, 0.35)
	table.insert(secondary, rankLine)
	buyButton(content, "BuyRankUp", ShopCatalog.RankUp.Robux, 816, 597, 160, 72)

	-- Close: the kit's red X, chunkier, top-right (drawn last so it sits on top).
	local closeShadow = box(panel, "CloseShadow", { "#1B1230", "#1B1230" }, 0, 26)
	place(closeShadow, 1012, 21, 76, 76)
	local isOpen = false
	local closeShop: () -> ()
	local close = UiKit.closeButton(panel, function()
		closeShop()
	end)
	close.BackgroundColor3 = rgb("#F23A5C")
	corner(close, 26)
	place(close, 1012, 15, 76, 76)
	close.TextColor3 = Color3.new(1, 1, 1)
	outline(close, 6)
	outline(close, 5, Enum.ApplyStrokeMode.Contextual);
	(close:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MaxTextSize = 100

	-- Every size floor inside the shop, so a small screen can shrink the whole shop evenly.
	local floors: { { constraint: UISizeConstraint | UITextSizeConstraint, min: any } } = {}
	for _, d in panel:GetDescendants() do
		if d:IsA("UISizeConstraint") then
			table.insert(floors, { constraint = d, min = d.MinSize })
		elseif d:IsA("UITextSizeConstraint") then
			table.insert(floors, { constraint = d, min = d.MinTextSize })
		end
	end

	-- Outlines are pixels, so scale them (and hide small sub-lines) with the shop's on-screen size.
	local function rescale()
		local scale = content.AbsoluteSize.X / DESIGN.X
		if scale <= 0 then
			return
		end
		-- Below 44 px buy buttons (only phones narrower than about 700 px, even with the phone layout) the
		-- floors would push buttons into each other, so the shop shrinks evenly there instead.
		local compact = BUY_HEIGHT * scale < UiKit.MIN_TOUCH
		for _, floor in floors do
			local c = floor.constraint
			if c:IsA("UISizeConstraint") then
				c.MinSize = if compact then Vector2.zero else floor.min
			elseif c:IsA("UITextSizeConstraint") then
				c.MinTextSize = if compact then 1 else floor.min
			end
		end
		for _, entry in strokes do
			entry.stroke.Thickness = math.max(1, entry.px * scale)
		end
		for _, line in secondary do
			line.Visible = scale >= SECONDARY_MIN_SCALE
		end
	end
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

	-- Cart button (left, clear of the thumbstick and the HUD pill), with a word under it.
	local cart = Instance.new("ImageButton")
	cart.Name = "ShopCart"
	cart.BackgroundTransparency = 1
	cart.Image = ShopController.CART_IMAGE
	cart.ScaleType = Enum.ScaleType.Fit
	cart.AnchorPoint = Vector2.new(0, 0.5)
	cart.Position = UDim2.new(0, 12, 0.42, 0)
	cart.Size = UDim2.fromScale(1, 0.17) -- the square constraint fits it to the height
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = cart
	local cartSize = Instance.new("UISizeConstraint")
	cartSize.MinSize = Vector2.new(UiKit.ICON_BUTTON_MIN, UiKit.ICON_BUTTON_MIN)
	cartSize.Parent = cart
	local cartWord = UiKit.label("Label", cart, 26)
	cartWord.Text = "Shop"
	cartWord.AnchorPoint = Vector2.new(0.5, 1)
	cartWord.Position = UDim2.fromScale(0.5, 1.12)
	cartWord.Size = UDim2.fromScale(1, 0.3)

	-- In the phone layout the shop covers the cart, so it hides while open; the X and B close the shop there.
	local phoneLayout = false
	local function syncCart()
		cart.Visible = not (isOpen and phoneLayout)
	end

	-- Desktop: the whole shop fits the safe area. Phone: it fills the width at touch size and scrolls.
	local function fit(screen: Vector2)
		local s = ShopController.phoneScale(screen)
		phoneLayout = s ~= nil
		syncCart()
		if s == nil then
			ratio.Parent = panel
			panel.Size = UDim2.fromScale(FIT, FIT)
			scroll.ScrollingEnabled = false
			scroll.Active = false
			scroll.CanvasSize = UDim2.new()
			content.AnchorPoint = Vector2.zero
			content.Position = UDim2.new()
			content.Size = UDim2.fromScale(1, 1)
			place(closeShadow, 1012, 21, 76, 76)
			place(close, 1012, 15, 76, 76)
			return
		end
		ratio.Parent = nil
		panel.Size = UDim2.fromScale(1, 1)
		scroll.ScrollingEnabled = true
		scroll.Active = true
		scroll.CanvasSize = UDim2.fromOffset(0, math.ceil(DESIGN.Y * s))
		content.AnchorPoint = Vector2.new(0.5, 0)
		content.Position = UDim2.new(0.5, -SCROLLBAR / 2, 0, 0)
		content.Size = UDim2.fromOffset(DESIGN.X * s, DESIGN.Y * s)
		-- Pinned where it sits on the canvas at the top, so the X looks the same before and after scrolling.
		local left = -SCROLLBAR / 2 - DESIGN.X * s / 2
		local function pin(object: GuiObject, y: number)
			object.Position = UDim2.new(0.5, left + 1012 * s, 0, y * s)
			object.Size = UDim2.fromOffset(76 * s, 76 * s)
		end
		pin(closeShadow, 21)
		pin(close, 15)
	end
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fit(screenGui.AbsoluteSize)
	end)

	local openToken = 0

	local function openShop()
		if isOpen then
			return
		end
		isOpen = true
		openToken += 1
		local token = openToken
		panel.Visible = true
		fit(screenGui.AbsoluteSize)
		scroll.CanvasPosition = Vector2.zero
		rescale()
		UiKit.setMenuBlur(true)
		-- Reduced motion: no growing pop, the blur fading in is the only entrance.
		pop.Scale = if GuiService.ReducedMotionEnabled then 1 else 0.85
		TweenService:Create(pop, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
		task.spawn(function()
			while isOpen and token == openToken do
				local ends = ShopCatalog.EVENT_ENDS
				local left = if ends then ends - os.time() else 0
				timer.Visible = left > 0
				timer.Text = ShopCatalog.countdownText(left)
				task.wait(1)
			end
		end)
		if RunService:IsClient() then -- specs build the shop outside a client
			if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				GuiService.SelectedObject = close -- gamepad starts on the X, B also closes
			end
			ContextActionService:BindAction(CLOSE_ACTION, function(_, inputState)
				if inputState == Enum.UserInputState.Begin then
					closeShop()
				end
				return Enum.ContextActionResult.Sink
			end, false, Enum.KeyCode.ButtonB)
		end
	end

	closeShop = function()
		if not isOpen then
			return
		end
		isOpen = false
		panel.Visible = false
		syncCart()
		UiKit.setMenuBlur(false)
		if RunService:IsClient() then
			if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
				GuiService.SelectedObject = nil
			end
			ContextActionService:UnbindAction(CLOSE_ACTION)
		end
	end

	local function toggle()
		if isOpen then
			closeShop()
		else
			openShop()
		end
	end
	cart.Activated:Connect(toggle)

	cart.Parent = screenGui
	panel.Parent = screenGui
	return { cart = cart, panel = panel, open = openShop, close = closeShop, toggle = toggle, fit = fit }
end

function ShopController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5 -- above the HUD and spectate bar
	ShopController.build(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return ShopController
