--!strict
-- The UI kit (#140): the only pieces menus and HUDs are built from, so every screen matches without
-- hand-fixing. Pieces are drawn in code (UICorner, UIStroke), so they cost no textures on low-end phones.
-- Each piece and when to use it: docs/UI-KIT.md. Add a piece here only with the front-end design owner.

local UiKit = {}

export type ButtonKind = "Primary" | "Secondary"

UiKit.Colors = {
	Ink = Color3.fromRGB(20, 20, 30), -- text stroke and text on yellow
	Panel = Color3.fromRGB(25, 25, 40), -- panels, HUD pill, bars
	PanelLight = Color3.fromRGB(60, 60, 92), -- secondary buttons, unselected tabs
	Text = Color3.new(1, 1, 1),
	Accent = Color3.fromRGB(255, 220, 90), -- HUD yellow: primary action, selected tab, points (Signature Colour Language)
	Danger = Color3.fromRGB(255, 85, 50), -- knockout red-orange: close, ELIMINATED, badges
}

UiKit.FONT = Font.fromEnum(Enum.Font.FredokaOne)
UiKit.PANEL_TRANSPARENCY = 0.25
UiKit.RADIUS = UDim.new(0.3, 0) -- scale, so pieces stay round at any size
UiKit.MIN_TOUCH = 44 -- px, Roblox's minimum touch target
UiKit.MIN_TEXT = 14 -- px, smallest text that reads on a phone

local function rounded(object: GuiObject, radius: UDim?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UiKit.RADIUS
	corner.Parent = object
end

local function tappable(object: GuiObject)
	local size = Instance.new("UISizeConstraint")
	size.MinSize = Vector2.new(UiKit.MIN_TOUCH, UiKit.MIN_TOUCH)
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
	stroke.Thickness = 2
	stroke.Color = UiKit.Colors.Ink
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

-- Primary: yellow with dark text (one per screen, the main action). Secondary: panel-light with white text.
-- AutoButtonColor gives the pressed (and hover) state on every input type.
function UiKit.button(name: string, parent: Instance, text: string, kind: ButtonKind, onPress: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AutoButtonColor = true
	button.BackgroundColor3 = if kind == "Primary" then UiKit.Colors.Accent else UiKit.Colors.PanelLight
	button.FontFace = UiKit.FONT
	button.Text = text
	button.TextColor3 = if kind == "Primary" then UiKit.Colors.Ink else UiKit.Colors.Text
	button.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = UiKit.MIN_TEXT
	limit.MaxTextSize = 40
	limit.Parent = button
	rounded(button)
	tappable(button)
	button.Activated:Connect(onPress)
	button.Parent = parent
	return button
end

function UiKit.setTabSelected(tab: TextButton, selected: boolean)
	tab.BackgroundColor3 = if selected then UiKit.Colors.Accent else UiKit.Colors.PanelLight
	tab.TextColor3 = if selected then UiKit.Colors.Ink else UiKit.Colors.Text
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
	return `R$ {withCommas}`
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

return UiKit
