-- Adapted from third_party/rmp-kit/code/tutorial/src/RmpTutorial.luau and examples/Tutorial.client.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The first-minute tutorial's card (#163). Wordless for players who can't read yet (persona Zoey): one icon in a
-- UI kit card under the round HUD, a key chip on keyboard and gamepad, and a glow in the signature yellow on the
-- step's target (the countdown pill, or the shove button on touch). Steps pop in with overshoot; a finished step
-- ticks, pops and gets a small burst from the VFX kit. The server decides everything (TutorialService); this only
-- draws its `Tutorial` attribute and sends "skip" or "hint". It never blocks input, and shows nothing outside the
-- moment a step can be done (TutorialView.focus). From the kit: the focus rule, the stuck nudge once per step, the
-- two-tap skip and cleanup on every change. Its text banner and world beam weren't ported: our targets are on the
-- HUD, and a beam needs a world target no step has.
-- Spec: tests/unit/client/TutorialController.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local TutorialSteps = require(ReplicatedStorage.Shared.Tutorial.TutorialSteps)
local TutorialView = require(ReplicatedStorage.Shared.Tutorial.TutorialView)
local ImpactBurst = require(script.Parent.Parent.vfx.ImpactBurst)
local UiKit = require(script.Parent.Parent.ui.UiKit)

type Step = TutorialSteps.Step

local TUNING = Config.Tutorial
local CARD_SIZE = 72 -- px: one big icon, readable on a Galaxy A06 without covering the play space
local DONE_GLYPH = "✔"
local CELEBRATE_SECONDS = 0.8

export type Card = {
	frame: Frame,
	icon: TextLabel,
	key: TextLabel,
	skip: TextButton,
	show: (step: Step, device: TutorialSteps.Device) -> (),
	hide: () -> (),
	celebrate: () -> (),
	nudge: () -> (),
	pressSkip: () -> (),
	glow: (target: GuiObject?) -> Frame?,
	destroy: () -> (),
}

local TutorialController = {}

local function reducedMotion(): boolean
	return GuiService.ReducedMotionEnabled
end

local function scaleOf(object: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = object
	return scale
end

-- Builds the card in `screenGui`. `onSkip` runs on the second tap of the X.
function TutorialController.build(screenGui: ScreenGui, onSkip: () -> ()): Card
	local tweens: { [string]: Tween } = {}
	local function stop(key: string)
		local running = tweens[key]
		if running then
			running:Cancel()
			tweens[key] = nil
		end
	end
	local function play(key: string, object: Instance, info: TweenInfo, goal: { [string]: any })
		stop(key)
		local tween = TweenService:Create(object, info, goal)
		tweens[key] = tween
		tween:Play()
	end

	local frame = UiKit.panel("TutorialCard", screenGui)
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 96)
	frame.Size = UDim2.fromOffset(CARD_SIZE, CARD_SIZE)
	frame.Visible = false
	local outline = Instance.new("UIStroke")
	outline.Color = UiKit.Colors.Ink
	outline.Thickness = UiKit.OUTLINE
	outline.Parent = frame
	local pop = scaleOf(frame)

	local icon = UiKit.label("Icon", frame, 48)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.8, 0.8)
	local iconBeat = scaleOf(icon)

	-- The key to press, as a yellow chip on the corner ("F", "R2"): a glyph, not a sentence.
	local key = UiKit.label("Key", frame, 24)
	key.AnchorPoint = Vector2.new(0.5, 0.5)
	key.Position = UDim2.fromScale(0.9, 0.9)
	key.Size = UDim2.fromOffset(34, 26)
	key.BackgroundTransparency = 0
	key.BackgroundColor3 = UiKit.Colors.Accent
	key.TextColor3 = UiKit.Colors.Ink
	key.Visible = false
	local chipCorner = Instance.new("UICorner")
	chipCorner.CornerRadius = UDim.new(0.3, 0)
	chipCorner.Parent = key

	local confirming = false
	local confirmThread: thread? = nil
	local skip = UiKit.closeButton(frame, function() end)
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(0.5, 0.5)
	skip.Position = UDim2.new(1, 4, 0, -4) -- hangs over the corner, like every kit window's X
	local skipBeat = scaleOf(skip)

	local function pressSkip()
		if confirming then
			confirming = false
			if confirmThread then
				task.cancel(confirmThread)
			end
			skipBeat.Scale = 1
			onSkip()
			return
		end
		-- First tap: the X swells and waits for a second tap, so a stray tap doesn't end the tutorial.
		confirming = true
		skipBeat.Scale = 1.3
		confirmThread = task.delay(TUNING.SkipConfirmSeconds, function()
			confirming = false
			skipBeat.Scale = 1
		end)
	end
	skip.Activated:Connect(pressSkip)

	local ring: Frame? = nil
	local function glow(target: GuiObject?): Frame?
		if ring then
			ring:Destroy()
			ring = nil
		end
		stop("ring")
		if target == nil then
			return nil
		end
		local made = Instance.new("Frame")
		made.Name = "TutorialGlow"
		made.AnchorPoint = Vector2.new(0.5, 0.5)
		made.Position = UDim2.fromScale(0.5, 0.5)
		made.Size = UDim2.new(1, 14, 1, 14)
		made.BackgroundTransparency = 1
		made.ZIndex = 10
		local corner = Instance.new("UICorner")
		local own = target:FindFirstChildOfClass("UICorner")
		corner.CornerRadius = if own then own.CornerRadius else UDim.new(0.5, 0)
		corner.Parent = made
		local stroke = Instance.new("UIStroke")
		stroke.Color = UiKit.Colors.Accent -- "do this" (Signature Colour Language)
		stroke.Thickness = 4
		stroke.Parent = made
		local beat = scaleOf(made)
		made.Parent = target
		ring = made
		if not reducedMotion() then
			local info = TweenInfo.new(TUNING.PulseSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			play("ring", beat, info, { Scale = 1.12 })
		end
		return made
	end

	local function show(step: Step, device: TutorialSteps.Device)
		local fresh = not frame.Visible or icon.Text ~= step.icon
		icon.Text = step.icon
		icon.TextColor3 = UiKit.Colors.Text
		local glyph = TutorialView.keyGlyph(step, device)
		key.Text = glyph or ""
		key.Visible = glyph ~= nil
		frame.Visible = true
		if fresh and not reducedMotion() then
			pop.Scale = 0
			play("pop", pop, TweenInfo.new(TUNING.PopSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			})
			local beat = TweenInfo.new(TUNING.PulseSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			play("icon", iconBeat, beat, { Scale = 1.08 })
		else
			pop.Scale = 1
		end
	end

	-- Idle loops stop while hidden (nothing animates off screen on Kai's phone).
	local function hide()
		frame.Visible = false
		stop("icon")
		glow(nil)
	end

	-- The reward beat: the icon turns into a yellow tick and bounces. Instant, no wait on the server.
	local function celebrate()
		frame.Visible = true
		key.Visible = false
		icon.Text = DONE_GLYPH
		icon.TextColor3 = UiKit.Colors.Accent
		glow(nil)
		if reducedMotion() then
			pop.Scale = 1
		else
			pop.Scale = 1.35
			play("pop", pop, TweenInfo.new(TUNING.PopSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			})
		end
	end

	-- Stuck: the card wiggles once. Motion only, so reduced motion keeps the glow and skips it.
	local function nudge()
		if reducedMotion() then
			return
		end
		frame.Rotation = 8
		play("nudge", frame, TweenInfo.new(0.5, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 })
	end

	local function destroy()
		for _, tween in tweens do
			tween:Cancel()
		end
		if confirmThread then
			task.cancel(confirmThread)
		end
		glow(nil)
		frame:Destroy()
	end

	return {
		frame = frame,
		icon = icon,
		key = key,
		skip = skip,
		show = show,
		hide = hide,
		celebrate = celebrate,
		nudge = nudge,
		pressSkip = pressSkip,
		glow = glow,
		destroy = destroy,
	}
end

local function device(): TutorialSteps.Device
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Touch then
		return "Touch"
	elseif input == Enum.PreferredInput.Gamepad then
		return "Gamepad"
	end
	return "Keyboard"
end

-- Where each target lives: other controllers' HUD, found by name (read only).
local function findTarget(playerGui: Instance, target: string?): GuiObject?
	local path: { string }? = if target == "RoundHud"
		then { "RoundHud", "Pill" }
		elseif target == "ShoveButton" then { "Shove", "ShoveButton" }
		else nil
	if path == nil then
		return nil
	end
	local node: Instance? = playerGui
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return if node and node:IsA("GuiObject") then node else nil
end

function TutorialController.start()
	local player = Players.LocalPlayer :: Player
	local playerGui = player:WaitForChild("PlayerGui")
	local roundState = ReplicatedStorage:WaitForChild("RoundState")

	local gui = Instance.new("ScreenGui")
	gui.Name = "Tutorial"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- the same as RoundHud, so the card lines up under it
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local card = TutorialController.build(gui, function()
		Remotes.Tutorial:FireServer("skip")
	end)

	local seen: { [string]: boolean } = {}
	local primed = false -- the first state only fills `seen`: no reward beats for steps done before this join
	local shownId: string? = nil
	local hintThread: thread? = nil
	local celebrating = false
	local render: () -> ()

	-- Keep the card just under the round HUD's pill, wherever the pill is drawn on this screen.
	local function place()
		local pill = findTarget(playerGui, "RoundHud")
		if pill then
			local x = pill.AbsolutePosition.X + pill.AbsoluteSize.X / 2 - gui.AbsolutePosition.X
			local y = pill.AbsolutePosition.Y + pill.AbsoluteSize.Y - gui.AbsolutePosition.Y + 44 -- clears the X, which overhangs the card's top corner
			card.frame.Position = UDim2.fromOffset(x, y)
		end
	end

	local function scheduleHint(step: Step)
		if hintThread then
			task.cancel(hintThread)
			hintThread = nil
		end
		local after = step.hintAfter
		if after == nil then
			return
		end
		hintThread = task.delay(after, function()
			hintThread = nil
			card.nudge()
			Remotes.Tutorial:FireServer("hint", step.id)
		end)
	end

	render = function()
		if celebrating then
			return
		end
		local state = TutorialView.decode(player:GetAttribute("Tutorial"))
		if state == nil then
			return
		end
		local fresh = TutorialView.newlyDone(seen, state)
		if primed and #fresh > 0 then
			celebrating = true
			card.celebrate()
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local scale = if state.finished then 1.2 else 0.6
				ImpactBurst.play(root.Position, Vector3.yAxis, { palette = "win", scale = scale, important = true })
			end
			UiKit.playSound("Click") -- the tick; never the only cue (Zoey plays muted)
			task.delay(CELEBRATE_SECONDS, function()
				celebrating = false
				shownId = nil
				render()
			end)
			return
		end
		primed = true
		local step = TutorialView.focus(
			state,
			TutorialSteps.list,
			roundState:GetAttribute("Phase"),
			player:GetAttribute("RoundStatus")
		)
		if step == nil then
			shownId = nil
			if hintThread then
				task.cancel(hintThread)
				hintThread = nil
			end
			card.hide()
			return
		end
		place()
		card.show(step, device())
		if step.id ~= shownId then
			shownId = step.id
			card.glow(findTarget(playerGui, step.target))
			scheduleHint(step)
		end
	end

	player:GetAttributeChangedSignal("Tutorial"):Connect(render)
	player:GetAttributeChangedSignal("RoundStatus"):Connect(render)
	roundState:GetAttributeChangedSignal("Phase"):Connect(render)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(render)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	render()
end

return TutorialController
