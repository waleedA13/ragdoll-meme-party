--!strict
-- The UI kit (#140): the only pieces menus and HUDs are built from, so every screen matches without
-- hand-fixing. Pieces are drawn in code (UICorner, UIStroke), so they cost no textures on low-end phones.
-- Each piece and when to use it: docs/UI-KIT.md. Add a piece here only with the front-end design owner.
-- Buttons follow the slab construction of the licensed rmp-kit UI ("Ink and Candy",
-- third_party/rmp-kit/code/ui, licensed, see third_party/LICENSES.md) and the folk-stud-ui skill: a lit face on a
-- darker lip with a solid ink outline, flat when it can't be pressed. Our colours and API stay.

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Sfx = require(script.Parent.Parent.sfx.Sfx)

local UiKit = {}

export type ButtonKind = "Primary" | "Secondary"

UiKit.Colors = {
	Ink = Color3.fromRGB(20, 20, 30), -- text stroke and text on yellow
	Panel = Color3.fromRGB(25, 25, 40), -- panels, HUD pill, bars
	PanelLight = Color3.fromRGB(60, 60, 92), -- secondary buttons, unselected tabs
	Text = Color3.new(1, 1, 1),
	Accent = Color3.fromRGB(255, 220, 90), -- HUD yellow: primary action, selected tab, points (Signature Colour Language)
	Danger = Color3.fromRGB(255, 85, 50), -- knockout red-orange: close, ELIMINATED, badges, can't afford
	Disabled = Color3.fromRGB(96, 96, 108), -- grey means unusable (Roblox convention)
	DisabledText = Color3.fromRGB(176, 176, 186),
}

UiKit.FONT = Font.fromEnum(Enum.Font.FredokaOne)
UiKit.PANEL_TRANSPARENCY = 0.25
UiKit.RADIUS = UDim.new(0.3, 0) -- scale, so pieces stay round at any size
UiKit.MIN_TOUCH = 44 -- px, Roblox's minimum touch target
UiKit.MIN_TEXT = 14 -- px, smallest text that reads on a phone
UiKit.ROBUX = utf8.char(0xE002) -- Roblox's Robux glyph; every shop we studied prices with it, and it renders in any font
UiKit.ICON_BUTTON_MIN = 64 -- px, smallest icon button whose word still fits at MIN_TEXT
UiKit.OUTLINE = 3 -- px, solid ink outline on every button (rmp-kit: 3)
UiKit.TEXT_STROKE = 2.5 -- px, ink stroke on text (rmp-kit button and title text)
UiKit.LIP = 0.17 -- share of a button's height that is its darker lip

-- Roblox's own first-party UI pack (creator Roblox, free): one family, so every menu sounds like one product.
-- Picked and load-checked in the vault's Folk Stud practice session (Practice/Prototypes/.../notes.md).
UiKit.Sounds = {
	Click = "rbxassetid://15675059323", -- Roblox_UI_Bright_Click
	Open = "rbxassetid://15675028888", -- Roblox_UI_Whoosh_02
	Close = "rbxassetid://15675012262", -- Roblox_UI_Whoosh_04
}

local function rounded(object: GuiObject, radius: UDim?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UiKit.RADIUS
	corner.Parent = object
end

local function tappable(object: GuiObject, side: number?)
	local size = Instance.new("UISizeConstraint")
	size.MinSize = Vector2.one * (side or UiKit.MIN_TOUCH)
	size.Parent = object
end

-- White FredokaOne with a dark stroke, scaled to its box between MIN_TEXT and maxSize.
function UiKit.label(name: string, parent: Instance, maxSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = UiKit.FONT
	label.TextColor3 = UiKit.Colors.Text
	label.TextScaled = true
	label.Text = ""
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize
	limit.MinTextSize = UiKit.MIN_TEXT
	limit.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = UiKit.TEXT_STROKE
	stroke.Color = UiKit.Colors.Ink
	stroke.LineJoinMode = Enum.LineJoinMode.Bevel -- Round fills the holes in O and 0; Miter spikes the corners
	stroke.Parent = label
	label.Parent = parent
	return label
end

-- The dark rounded frame every menu, bar and HUD pill sits on.
function UiKit.panel(name: string, parent: Instance): Frame
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.BackgroundColor3 = UiKit.Colors.Panel
	panel.BackgroundTransparency = UiKit.PANEL_TRANSPARENCY
	rounded(panel)
	panel.Parent = parent
	return panel
end

-- The bus the kit's sounds play on: the SFX kit's Master.UI (#162), so the UI and Master sliders reach them.
function UiKit.soundBus(): SoundGroup
	return Sfx.getBus("UI") :: SoundGroup
end

-- Plays one of UiKit.Sounds for this player only. Sound is never the only cue (persona Zoey plays muted).
function UiKit.playSound(name: string)
	if not RunService:IsClient() then -- specs build menus outside a client
		return
	end
	local group = UiKit.soundBus()
	local sound = group:FindFirstChild(name) :: Sound?
	if not sound then
		local created = Instance.new("Sound")
		created.Name = name
		created.SoundId = UiKit.Sounds[name]
		created.Volume = 0.5
		created.SoundGroup = group
		created.Parent = group
		sound = created
	end
	SoundService:PlayLocalSound(sound :: Sound)
end

-- The slab: one gradient over the button's own colour, lit at the top, then a hard step to a darker lip.
-- Gradients multiply, so this works on any colour, and setEnabled/paint keep working on BackgroundColor3.
local SLAB = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(1 - UiKit.LIP - 0.001, Color3.new(0.86, 0.86, 0.86)),
	ColorSequenceKeypoint.new(1 - UiKit.LIP, Color3.new(0.58, 0.58, 0.58)),
	ColorSequenceKeypoint.new(1, Color3.new(0.58, 0.58, 0.58)),
})
local PRESSED = Vector2.new(0, UiKit.LIP * 0.7) -- the face sinks into the lip while held

-- The slab button without a press handler. Pressed state: the face sinks into the lip, and AutoButtonColor
-- darkens it, on every input type.
local function slabButton(
	name: string,
	text: string,
	background: Color3,
	textColor: Color3,
	radius: UDim?,
	minSide: number?
): (TextButton, UIGradient)
	local button = Instance.new("TextButton")
	button.Name = name
	button.AutoButtonColor = true
	button.BackgroundColor3 = background
	button.FontFace = UiKit.FONT
	button.Text = text
	button.TextColor3 = textColor
	button.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = UiKit.MIN_TEXT
	limit.MaxTextSize = 40
	limit.Parent = button
	rounded(button, radius)
	tappable(button, minSide)
	-- Solid ink outline: reads as a sticker on any background, no texture.
	local border = Instance.new("UIStroke")
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Color = UiKit.Colors.Ink
	border.Thickness = UiKit.OUTLINE
	border.Parent = button
	local slab = Instance.new("UIGradient")
	slab.Name = "Slab"
	slab.Color = SLAB
	slab.Rotation = 90
	slab.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.06, 0)
	padding.PaddingBottom = UDim.new(UiKit.LIP + 0.04, 0)
	padding.Parent = button
	button.InputBegan:Connect(function(input: InputObject)
		if slab.Enabled and input.UserInputState == Enum.UserInputState.Begin then
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				slab.Offset = PRESSED
			end
		end
	end)
	button.InputEnded:Connect(function()
		slab.Offset = Vector2.zero
	end)
	return button, slab
end

-- Primary: yellow with dark text (one per screen, the main action). Secondary: panel-light with white text.
function UiKit.button(name: string, parent: Instance, text: string, kind: ButtonKind, onPress: () -> ()): TextButton
	local button = slabButton(
		name,
		text,
		if kind == "Primary" then UiKit.Colors.Accent else UiKit.Colors.PanelLight,
		if kind == "Primary" then UiKit.Colors.Ink else UiKit.Colors.Text
	)
	button.Activated:Connect(function()
		UiKit.playSound("Click")
		onPress()
	end)
	button.Parent = parent
	return button
end

-- A round, square slab for an in-round action held on touch (the shove), in the action's own signature
-- colour with a glyph in the kit's ink-stroked label. Centre-anchored, so a UIScale grows it from its centre.
-- No press handler and no Click sound: the caller reads InputBegan for hold-to-charge, and the action has its
-- own sounds. At least ICON_BUTTON_MIN, so it stays a big target next to Roblox's jump button.
-- A hold can end where the button never hears it (the finger slides off, or the button hides mid-hold when the
-- player is ragdolled), so the face also lifts on that same input ending anywhere and whenever it's hidden.
function UiKit.actionButton(name: string, parent: Instance, glyph: string, color: Color3): TextButton
	local button, slab = slabButton(name, "", color, UiKit.Colors.Ink, UDim.new(0.5, 0), UiKit.ICON_BUTTON_MIN)
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	local held: InputObject? = nil
	local function lift()
		held = nil
		slab.Offset = Vector2.zero
	end
	button.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			held = input
		end
	end)
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		if not button.Visible then
			lift()
		end
	end)
	-- A touch keeps its InputObject from start to end; a mouse press can end on a different one of its type.
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		local h = held
		if
			h
			and (input == h or (input.UserInputType == h.UserInputType and h.UserInputType ~= Enum.UserInputType.Touch))
		then
			lift()
		end
	end)
	button.Destroying:Connect(function()
		ended:Disconnect()
	end)
	Instance.new("UIAspectRatioConstraint").Parent = button
	local label = UiKit.label("Glyph", button, 100)
	label.Size = UDim2.fromScale(1, 1)
	label.Text = glyph
	button.Parent = parent
	return button
end

-- Sets a button's real colours, or stores them for later while it's greyed out.
local function paint(button: TextButton, background: Color3, text: Color3)
	if button:GetAttribute("KitDisabled") then
		button:SetAttribute("KitBackground", background)
		button:SetAttribute("KitText", text)
	else
		button.BackgroundColor3 = background
		button.TextColor3 = text
	end
end

-- Grey and untappable while disabled (for example "already voted"); restores the button's own colours after.
function UiKit.setEnabled(button: TextButton, enabled: boolean)
	local disabled = button:GetAttribute("KitDisabled") == true
	if enabled == not disabled then
		return
	end
	if enabled then
		button:SetAttribute("KitDisabled", nil)
		paint(button, button:GetAttribute("KitBackground") :: Color3, button:GetAttribute("KitText") :: Color3)
	else
		button:SetAttribute("KitBackground", button.BackgroundColor3)
		button:SetAttribute("KitText", button.TextColor3)
		button:SetAttribute("KitDisabled", true)
		button.BackgroundColor3 = UiKit.Colors.Disabled
		button.TextColor3 = UiKit.Colors.DisabledText
	end
	button.Interactable = enabled
	button.AutoButtonColor = enabled
	local slab = button:FindFirstChild("Slab") :: UIGradient?
	if slab then
		slab.Enabled = enabled -- flat: no lip, so it reads as not pressable
		slab.Offset = Vector2.zero
	end
end

function UiKit.setTabSelected(tab: TextButton, selected: boolean)
	paint(
		tab,
		if selected then UiKit.Colors.Accent else UiKit.Colors.PanelLight,
		if selected then UiKit.Colors.Ink else UiKit.Colors.Text
	)
end

-- A tab is a secondary button that turns yellow while selected.
function UiKit.tab(name: string, parent: Instance, text: string, selected: boolean, onPress: () -> ()): TextButton
	local tab = UiKit.button(name, parent, text, "Secondary", onPress)
	UiKit.setTabSelected(tab, selected)
	return tab
end

-- Red-orange square "X", top-right of a panel by default. Gamepad players close with B in the menu itself.
function UiKit.closeButton(parent: Instance, onPress: () -> ()): TextButton
	local close = UiKit.button("Close", parent, "X", "Secondary", onPress)
	close.BackgroundColor3 = UiKit.Colors.Danger
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -6, 0, 6)
	close.Size = UDim2.fromOffset(UiKit.MIN_TOUCH, UiKit.MIN_TOUCH)
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = close
	return close
end

function UiKit.priceText(robux: number): string
	local digits = tostring(math.floor(robux))
	-- Insert a comma before every group of three digits from the right.
	local withCommas = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return `{UiKit.ROBUX} {withCommas}`
end

-- A yellow pill with the price in dark text: prices always read as yellow (points and rewards colour).
function UiKit.priceTag(parent: Instance, robux: number): Frame
	local tag = Instance.new("Frame")
	tag.Name = "PriceTag"
	tag.BackgroundColor3 = UiKit.Colors.Accent
	tag.Size = UDim2.fromOffset(88, 32)
	rounded(tag, UDim.new(0.5, 0))
	local text = UiKit.label("Price", tag, 24)
	text.Size = UDim2.fromScale(1, 1)
	text.TextColor3 = UiKit.Colors.Ink
	text.Text = UiKit.priceText(robux);
	(text:FindFirstChildOfClass("UIStroke") :: UIStroke).Enabled = false
	tag.Parent = parent
	return tag
end

-- Roblox convention: a price the player can't afford shows in red. Red on yellow is hard to read, so the
-- tag turns to the panel colour with red-orange text.
function UiKit.setPriceAffordable(tag: Frame, affordable: boolean)
	tag.BackgroundColor3 = if affordable then UiKit.Colors.Accent else UiKit.Colors.Panel
	local price = tag:FindFirstChildWhichIsA("TextLabel") :: TextLabel
	price.TextColor3 = if affordable then UiKit.Colors.Ink else UiKit.Colors.Danger
end

-- A small red-orange pill for "NEW", "BEST VALUE" or a count. Not tappable: it decorates another piece.
function UiKit.badge(parent: Instance, text: string): Frame
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.BackgroundColor3 = UiKit.Colors.Danger
	badge.Size = UDim2.fromOffset(64, 24)
	rounded(badge, UDim.new(0.5, 0))
	local label = UiKit.label("Text", badge, 18)
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	badge.Parent = parent
	return badge
end

-- Icon with a word under it, for lobby and HUD menu buttons (Shop, Spectate, Settings). Every strong game we
-- studied labels its icons (vault: Game UI References 2026-12-03). Size it square-ish with your own constraint.
function UiKit.iconButton(name: string, parent: Instance, image: string, text: string, onPress: () -> ()): TextButton
	local button = UiKit.button(name, parent, "", "Secondary", onPress)
	-- A word at the 14 px minimum needs about 64 px; smaller, "Spectate" clips on a phone (A06 capture).
	local size = button:FindFirstChildOfClass("UISizeConstraint") :: UISizeConstraint
	size.MinSize = Vector2.new(UiKit.ICON_BUTTON_MIN, UiKit.ICON_BUTTON_MIN)
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Image = image
	icon.ScaleType = Enum.ScaleType.Fit
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.fromScale(0.5, 0.08)
	icon.Size = UDim2.fromScale(0.8, 0.58)
	icon.Parent = button
	local word = UiKit.label("Label", button, 22)
	word.AnchorPoint = Vector2.new(0.5, 1)
	word.Position = UDim2.fromScale(0.5, 0.96)
	word.Size = UDim2.fromScale(0.94, 0.3)
	word.Text = text
	return button
end

-- A primary button with the price on it, for buying straight from a card (the Week 3 shop).
function UiKit.priceButton(parent: Instance, robux: number, onPress: () -> ()): TextButton
	return UiKit.button("Buy", parent, UiKit.priceText(robux), "Primary", onPress)
end

-- Blurs the game behind an open menu so the panel holds attention. One shared effect for every menu.
-- shortcut: always on when a menu opens; if low-end phones drop frames (Kai), skip it at low graphics quality.
function UiKit.setMenuBlur(on: boolean)
	local Lighting = game:GetService("Lighting")
	local blur = Lighting:FindFirstChild("MenuBlur") :: BlurEffect?
	if not blur then
		if not on then
			return
		end
		local created = Instance.new("BlurEffect")
		created.Name = "MenuBlur"
		created.Size = 16
		created.Enabled = false -- a new effect starts on; off here so the first open is seen (and heard) as one
		created.Parent = Lighting
		blur = created
	end
	if (blur :: BlurEffect).Enabled ~= on then
		UiKit.playSound(if on then "Open" else "Close") -- every full menu opens and closes through here
	end
	(blur :: BlurEffect).Enabled = on
end

return UiKit
