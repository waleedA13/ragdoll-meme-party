-- Adapted from third_party/rmp-kit/code/tutorial/src/RmpTutorial.luau and examples/Tutorial.client.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The first-minute tutorial's card (#163). Wordless for players who can't read yet (persona Zoey): one icon in a
-- UI kit card beside the round HUD's pill, a key chip on keyboard and gamepad, and, in the lobby, a few calm
-- pulses of a ring on the pill. Steps pop in with overshoot; a done step keeps its own icon, gets a tick badge,
-- pops and gets a small burst from the VFX kit; the finish is the biggest beat. The server decides everything
-- (TutorialService); this only draws its `Tutorial` attribute and sends "skip" or "hint". It never blocks input,
-- and shows nothing outside the moment a step can be done (TutorialView.focus). Prompts on the shove control
-- itself belong to the wordless round cues (#101), so nothing here touches the shove button.
-- From the kit: the focus rule, the stuck nudge once per step, the two-tap skip and cleanup on every change.
-- Its text banner and world beam weren't ported: our targets are on the HUD, and no step has a world target.
-- Spec: tests/unit/client/TutorialController.spec.luau (layout and beats: TutorialView.spec.luau)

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
type Beat = TutorialView.Beat

local TUNING = Config.Tutorial
local NO_INSETS: TutorialView.Insets = { left = 0, top = 0, right = 0, bottom = 0 } -- the gui is already inset
local EXIT_SECONDS = 0.15 -- exits are faster than entrances, no overshoot
local LOBBY_PULSES = 3 -- the lobby ring calms down after this many, in case the server waits for a second player

export type Card = {
	frame: Frame,
	icon: TextLabel,
	key: TextLabel,
	badge: Frame,
	skip: TextButton,
	show: (step: Step, device: TutorialSteps.Device) -> (),
	hide: () -> (),
	celebrate: (beat: Beat) -> (),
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

-- The tick, drawn as two ink strokes on a yellow disc: a text glyph could draw as an emoji that ignores colour.
local function tickBadge(parent: GuiObject): Frame
	local badge = Instance.new("Frame")
	badge.Name = "Done"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(0.88, 0.12)
	badge.Size = UDim2.fromOffset(28, 28)
	badge.BackgroundColor3 = UiKit.Colors.Accent -- points and rewards (Signature Colour Language)
	badge.Visible = false
	badge.ZIndex = 5
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = badge
	local outline = Instance.new("UIStroke")
	outline.Color = UiKit.Colors.Ink
	outline.Thickness = 2
	outline.Parent = badge
	local function stroke(name: string, x: number, y: number, length: number, rotation: number)
		local line = Instance.new("Frame")
		line.Name = name
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromScale(x, y)
		line.Size = UDim2.fromOffset(length, 4)
		line.Rotation = rotation
		line.BackgroundColor3 = UiKit.Colors.Ink
		line.BorderSizePixel = 0
		line.ZIndex = 6
		line.Parent = badge
	end
	stroke("Short", 0.36, 0.56, 9, 45)
	stroke("Long", 0.58, 0.47, 16, -50)
	badge.Parent = parent
	return badge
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
	local function play(key: string, object: Instance, info: TweenInfo, goal: { [string]: any }): Tween
		stop(key)
		local tween = TweenService:Create(object, info, goal)
		tweens[key] = tween
		tween:Play()
		return tween
	end

	local frame = UiKit.panel("TutorialCard", screenGui)
	frame.AnchorPoint = Vector2.new(0.5, 0.5) -- pops scale from the centre
	frame.Position = UDim2.new(0.5, 0, 0, 44)
	frame.Size = UDim2.fromOffset(72, 72)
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

	-- The key to press ("F", "R2"): a glyph, not a sentence. White like the shove, never the goal yellow.
	local key = UiKit.label("Key", frame, 24)
	key.AnchorPoint = Vector2.new(0.5, 0.5)
	key.Position = UDim2.fromScale(0.12, 0.88)
	key.Size = UDim2.fromOffset(34, 26)
	key.BackgroundTransparency = 0
	key.BackgroundColor3 = UiKit.Colors.Text
	key.TextColor3 = UiKit.Colors.Ink
	key.Visible = false
	local chipCorner = Instance.new("UICorner")
	chipCorner.CornerRadius = UDim.new(0.3, 0)
	chipCorner.Parent = key
	local chipOutline = Instance.new("UIStroke")
	chipOutline.Color = UiKit.Colors.Ink
	chipOutline.Thickness = 2
	chipOutline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	chipOutline.Parent = key

	local badge = tickBadge(frame)

	local confirming = false
	local confirmThread: thread? = nil
	local skip = UiKit.closeButton(frame, function() end)
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(0.5, 0.5)
	skip.Position = UDim2.new(1, 4, 1, 4) -- the outer bottom corner: away from the pill's timer
	local skipBeat = scaleOf(skip)

	local function settleSkip()
		confirming = false
		skip.Rotation = 0
		stop("skipWiggle")
		if reducedMotion() then
			stop("skip")
			skipBeat.Scale = 1
		else
			play("skip", skipBeat, TweenInfo.new(EXIT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Scale = 1,
			})
		end
	end

	local function pressSkip()
		if confirming then
			if confirmThread then
				task.cancel(confirmThread)
				confirmThread = nil
			end
			settleSkip()
			onSkip()
			return
		end
		-- First tap: the X swells and wobbles while it waits for a second tap, so a stray tap doesn't end it.
		confirming = true
		if reducedMotion() then
			skipBeat.Scale = 1.25 -- bigger, without the movement
		else
			play("skip", skipBeat, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1.25,
			})
			skip.Rotation = 6
			play("skipWiggle", skip, TweenInfo.new(0.4, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
				Rotation = 0,
			})
		end
		confirmThread = task.delay(TUNING.SkipConfirmSeconds, function()
			confirmThread = nil
			settleSkip()
		end)
	end
	skip.Activated:Connect(pressSkip)

	local ring: Frame? = nil
	-- A few calm pulses on a HUD piece (never a control: #101 prompts on those), then it rests.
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
		stroke.Color = UiKit.Colors.Accent -- the countdown is the round's goal line (Signature Colour Language)
		stroke.Thickness = 4
		stroke.Parent = made
		local beat = scaleOf(made)
		made.Parent = target
		ring = made
		if not reducedMotion() then
			local repeats = LOBBY_PULSES * 2 - 1 -- out and back is one pulse; ends at rest
			local info =
				TweenInfo.new(TUNING.PulseSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, repeats, true)
			play("ring", beat, info, { Scale = 1.12 })
		end
		return made
	end

	local hiding = false

	local function show(step: Step, device: TutorialSteps.Device)
		local fresh = not frame.Visible or hiding or icon.Text ~= step.icon
		hiding = false
		icon.Text = step.icon
		badge.Visible = false
		local glyph = TutorialView.keyGlyph(step, device)
		key.Text = glyph or ""
		key.Visible = glyph ~= nil
		frame.Visible = true
		if fresh and not reducedMotion() then
			pop.Scale = 0
			iconBeat.Scale = 1
			play("pop", pop, TweenInfo.new(TUNING.PopSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			})
			local beat = TweenInfo.new(TUNING.PulseSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			play("icon", iconBeat, beat, { Scale = 1.08 })
		elseif fresh then
			stop("pop")
			stop("icon")
			pop.Scale = 1
			iconBeat.Scale = 1
		end
	end

	-- A short exit (In easing, no overshoot), then hidden. A show during the exit cancels it. Idle loops stop
	-- while hidden (nothing animates off screen on Kai's phone).
	local function hide()
		stop("icon")
		stop("nudge")
		glow(nil)
		if not frame.Visible or hiding then
			return
		end
		if reducedMotion() then
			stop("pop")
			frame.Visible = false
			return
		end
		hiding = true
		local exit = play("pop", pop, TweenInfo.new(EXIT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Scale = 0,
		})
		exit.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and hiding then
				hiding = false
				frame.Visible = false
			end
		end)
	end

	-- The reward beat: the done step's own icon with a tick badge, instantly. The finish pops its icon higher.
	local function celebrate(beat: Beat)
		hiding = false
		frame.Visible = true
		key.Visible = false
		icon.Text = beat.icon
		badge.Visible = true
		glow(nil)
		stop("icon")
		frame.Rotation = 0
		stop("nudge")
		if reducedMotion() then
			stop("pop")
			pop.Scale = 1
			iconBeat.Scale = 1
		elseif beat.final then
			pop.Scale = 1
			stop("pop")
			iconBeat.Scale = 0.6
			play("icon", iconBeat, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = beat.popScale,
			})
		else
			iconBeat.Scale = 1
			pop.Scale = beat.popScale
			play("pop", pop, TweenInfo.new(TUNING.PopSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			})
		end
	end

	-- Stuck: the card wiggles once. Motion only, so reduced motion skips it.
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
		badge = badge,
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

-- Where each target lives: another controller's HUD, found by name (read only).
local function findTarget(playerGui: Instance, target: string?): GuiObject?
	if target ~= "RoundHud" then
		return nil
	end
	local hud = playerGui:FindFirstChild("RoundHud")
	local pill = hud and hud:FindFirstChild("Pill")
	return if pill and pill:IsA("GuiObject") then pill else nil
end

function TutorialController.start()
	local player = Players.LocalPlayer :: Player
	local playerGui = player:WaitForChild("PlayerGui")
	local roundState = ReplicatedStorage:WaitForChild("RoundState")

	local gui = Instance.new("ScreenGui")
	gui.Name = "Tutorial"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- the same as RoundHud, so the card lines up beside it
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local card = TutorialController.build(gui, function()
		Remotes.Tutorial:FireServer("skip")
	end)

	local seen: { [string]: boolean } = {}
	local primed = false -- the first state only fills `seen`: no reward beats for steps done before this join
	local shownId: string? = nil
	local ringOn: GuiObject? = nil
	local hintThread: thread? = nil
	local celebrating = false
	local render: () -> ()

	-- Beside the round HUD's pill (TutorialView.cardLayout): in the HUD row, clear of the character.
	local function place()
		local layout = TutorialView.cardLayout(gui.AbsoluteSize, NO_INSETS)
		local rect = layout.card
		card.frame.Position = UDim2.fromOffset(rect.x + rect.w / 2, rect.y + rect.h / 2)
		card.frame.Size = UDim2.fromOffset(rect.w, rect.h)
	end

	local function cancelHint()
		if hintThread then
			task.cancel(hintThread)
			hintThread = nil
		end
	end

	local function scheduleHint(step: Step)
		cancelHint()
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
		local beat = if primed then TutorialView.beat(fresh, state, TutorialSteps.list) else nil
		primed = true
		if beat then
			celebrating = true
			cancelHint()
			ringOn = nil
			card.celebrate(beat)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local scale = if beat.final then 1.2 else 0.6
				ImpactBurst.play(root.Position, Vector3.yAxis, { palette = "win", scale = scale, important = true })
			end
			-- Never the only cue (Zoey plays muted). The finish gets the kit's bigger Open sound.
			UiKit.playSound(if beat.final then "Open" else "Click")
			task.delay(beat.holdSeconds, function()
				celebrating = false
				shownId = nil
				render()
			end)
			return
		end
		local step = TutorialView.focus(
			state,
			TutorialSteps.list,
			roundState:GetAttribute("Phase"),
			player:GetAttribute("RoundStatus")
		)
		if step == nil then
			shownId = nil
			ringOn = nil
			cancelHint()
			card.hide()
			return
		end
		place()
		card.show(step, device())
		if step.id ~= shownId then
			shownId = step.id
			scheduleHint(step)
		end
		-- Retried on every render, so a target that appears later (RoundHud built after us) still gets its ring.
		local target = findTarget(playerGui, step.target)
		if target ~= ringOn then
			ringOn = target
			card.glow(target)
		end
	end

	player:GetAttributeChangedSignal("Tutorial"):Connect(render)
	player:GetAttributeChangedSignal("RoundStatus"):Connect(render)
	roundState:GetAttributeChangedSignal("Phase"):Connect(render)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(render)
	playerGui.ChildAdded:Connect(function(child)
		if child.Name == "RoundHud" then
			render()
		end
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	render()
end

return TutorialController
