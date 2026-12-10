--!strict
-- Wordless round cues (#101): in a player's first rounds this session, show where to go and what to press
-- without words or sound (persona Zoey: can't read yet, plays muted; vault: captainamado "Invisible tutorials").
--   Round start: a bouncing yellow chevron over the round's goal, and the goal glows yellow through walls, for a
--   few seconds. Yellow means "do this" (Signature Colour Language, docs/UI-KIT.md). The chevron is a ScreenGui
--   frame placed at the goal's screen point each frame, so it reads from any camera (the course camera looks
--   straight down the course), shows even when the far goal isn't drawn yet, and waits at the screen edge,
--   turned toward the goal, when the goal is off screen.
--   First time another player is in shove reach: a white ring pulses out from behind the touch shove button,
--   or on PC and gamepad a big key (F, or the gamepad's R2 image) pops up next to the shove's hand. Once per
--   round, shown only when it can really be seen, and never again after the player's first shove that hits.
-- This PR owns every prompt on the shove control and the goal marker in the world; the tutorial (#163) keeps
-- its card, reward beats and finish (HANDOFF section 7, 2026-12-09).
-- Every decision (which cues, the marker's pose, reach, when cues end, which prompt) is the pure rule
-- src/shared/Onboarding/WordlessCues.luau. Rounds are counted on this client from RoundState.Phase and
-- Player.RoundStatus (both server-set), so no remote and no server change. Cost: one small frame and one
-- Highlight for a few seconds, and a 4-per-second check over the player list until the shove prompt has shown.
-- No world scans.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WordlessCues = require(ReplicatedStorage.Shared.Onboarding.WordlessCues)
local UiKit = require(script.Parent.Parent.ui.UiKit)

local Tuning = WordlessCues.Tuning
local GOAL_YELLOW = UiKit.Colors.Accent
local SHOVE_WHITE = Color3.new(1, 1, 1) -- the shove's signature colour, as on its button
local INK = UiKit.Colors.Ink

local WordlessCueController = {}

local localPlayer = Players.LocalPlayer
local counter = WordlessCues.newCounter()
local cues = WordlessCues.forRound(0)
local shoveShown = false
local hasShoved = false -- landed a shove this session: the prompt is done for good
local cueRound = false -- a cue round is running (its cues end with Playing or the player's knockout)
-- Bumped whenever a cue round starts or ends; every running cue checks it and cleans itself up.
local token = 0
local gui: ScreenGui
local state: Instance

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The goal part inside the round's own arena, or nil while it hasn't streamed in.
local function findGoal(): BasePart?
	local roundId = state:GetAttribute("RoundId")
	local tag = WordlessCues.goalTag(roundId)
	if not tag or typeof(roundId) ~= "string" then
		return nil
	end
	local arenas = Workspace:FindFirstChild("Arenas")
	return WordlessCues.pickGoal(CollectionService:GetTagged(tag), arenas and arenas:FindFirstChild(roundId))
end

-- Looks for the goal while the cue window is open (CourseCameraController retries for the same reason: the
-- far finish line may stream in late). nil for rounds without a goal, or if it never came.
local function waitForGoal(mine: number): BasePart?
	if WordlessCues.goalTag(state:GetAttribute("RoundId")) == nil then
		return nil
	end
	local started = os.clock()
	while mine == token and os.clock() - started < Tuning.MarkerSeconds do
		local goal = findGoal()
		if goal then
			return goal
		end
		task.wait(Tuning.GoalRetrySeconds)
	end
	return nil
end

-- One stroke of the chevron: a bar rotated into one side of a V.
local function bar(parent: Instance, name: string, color: Color3, side: number, grow: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5 + side * 0.17, 0.42)
	frame.Size = UDim2.new(0.56, grow, 0.2, grow)
	frame.Rotation = side * -45
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	frame.Parent = parent
	return frame
end

-- Round start: a yellow chevron bouncing over the goal, and the goal glowing.
local function showGoal(mine: number, goal: BasePart)
	local reduced = GuiService.ReducedMotionEnabled

	local glow = Instance.new("Highlight")
	glow.Name = "GoalGlow"
	glow.Adornee = goal
	glow.FillColor = GOAL_YELLOW
	glow.OutlineColor = GOAL_YELLOW
	glow.FillTransparency = Tuning.GlowFill
	glow.OutlineTransparency = 0
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.Parent = goal
	if not reduced then
		TweenService:Create(
			glow,
			TweenInfo.new(Tuning.GlowPulseSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ FillTransparency = Tuning.GlowFillFaint }
		):Play()
	end

	local marker = Instance.new("Frame")
	marker.Name = "GoalMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Size = UDim2.fromOffset(Tuning.MarkerSize, Tuning.MarkerSize)
	marker.BackgroundTransparency = 1
	marker.Interactable = false
	local bounce = Instance.new("Frame")
	bounce.Name = "Chevron"
	bounce.AnchorPoint = Vector2.new(0.5, 0.5)
	bounce.Size = UDim2.fromScale(1, 1)
	bounce.BackgroundTransparency = 1
	bounce.Parent = marker
	local scale = Instance.new("UIScale")
	scale.Parent = bounce
	-- The ink bars first, a little bigger, then the yellow ones on top: an outlined sticker, readable on any
	-- background.
	local bars = {
		bar(bounce, "InkLeft", INK, -1, 10),
		bar(bounce, "InkRight", INK, 1, 10),
		bar(bounce, "Left", GOAL_YELLOW, -1, 0),
		bar(bounce, "Right", GOAL_YELLOW, 1, 0),
	}
	local lift = Vector3.new(0, goal.Size.Y / 2 + Tuning.MarkerLift, 0)
	local function pose(t: number): boolean
		local camera = Workspace.CurrentCamera
		if camera then
			local point = camera:WorldToViewportPoint(goal.Position + lift)
			local inset = gui.AbsolutePosition
			local at, rotation =
				WordlessCues.markerPlace(Vector3.new(point.X - inset.X, point.Y - inset.Y, point.Z), gui.AbsoluteSize)
			marker.Position = UDim2.fromOffset(at.X, at.Y)
			marker.Rotation = rotation
		end
		local p = WordlessCues.markerPose(t, reduced)
		scale.Scale = p.scale
		bounce.Position = UDim2.new(0.5, 0, 0.5, p.offset)
		for _, b in bars do
			b.BackgroundTransparency = p.transparency
		end
		return p.done
	end
	pose(0)
	marker.Parent = gui

	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if pose(os.clock() - started) or mine ~= token or not goal:IsDescendantOf(Workspace) then
			connection:Disconnect()
			marker:Destroy()
			local fade = TweenInfo.new(Tuning.MarkerFadeSeconds)
			TweenService:Create(glow, fade, { FillTransparency = 1, OutlineTransparency = 1 }):Play()
			task.delay(Tuning.MarkerFadeSeconds, function()
				glow:Destroy()
			end)
		end
	end)
end

-- Whether another player still in the round stands where a shove right now would hit them.
local function someoneInReach(): boolean
	local root = rootOf(localPlayer.Character)
	if not root then
		return false
	end
	local others: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer and player:GetAttribute("RoundStatus") == "Alive" then
			local other = rootOf(player.Character)
			if other then
				table.insert(others, other.Position)
			end
		end
	end
	return WordlessCues.inShoveReach(root.Position, root.CFrame.LookVector, others)
end

-- One ring: an ink circle under a white one, so it reads on any background.
local function ring(parent: Instance, center: Vector2, width: number, z: number): (Frame, UIScale, { UIStroke })
	local frame = Instance.new("Frame")
	frame.Name = "CueRing"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(center.X, center.Y)
	frame.Size = UDim2.fromOffset(width, width)
	frame.BackgroundTransparency = 1
	frame.ZIndex = z
	frame.Active = false
	frame.Interactable = false -- a picture: it never takes the touch meant for the button
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	local ink = Instance.new("UIStroke")
	ink.Color = INK
	ink.Thickness = Tuning.RingInk
	ink.Parent = frame
	local white = Instance.new("Frame")
	white.BackgroundTransparency = 1
	white.Size = UDim2.fromScale(1, 1)
	white.ZIndex = z
	white.Interactable = false
	corner:Clone().Parent = white
	local stroke = Instance.new("UIStroke")
	stroke.Color = SHOVE_WHITE
	stroke.Thickness = Tuning.RingWhite
	stroke.Parent = white
	white.Parent = frame
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	frame.Parent = parent
	return frame, scale, { ink, stroke }
end

-- Touch: white rings that come out from behind the shove button (ShoveController's PlayerGui.Shove.ShoveButton).
-- Each ring is a square sibling of the button in the same ScreenGui, sized from the button's width and one
-- ZIndex below it, so the button's padding can't squash it. Returns false, and draws nothing, while the button
-- is missing or hidden (ShoveController hides it while the player is ragdolled or out).
local function pulseShoveButton(mine: number): boolean
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local shoveGui = playerGui and playerGui:FindFirstChild("Shove")
	local button = shoveGui and shoveGui:FindFirstChild("ShoveButton")
	if not shoveGui or not shoveGui:IsA("ScreenGui") or not shoveGui.Enabled then
		return false
	end
	if not button or not button:IsA("GuiObject") or not button.Visible or button.AbsoluteSize.X <= 0 then
		return false
	end
	local reduced = GuiService.ReducedMotionEnabled
	local function where(): (Vector2, number)
		return button.AbsolutePosition + button.AbsoluteSize / 2 - shoveGui.AbsolutePosition, button.AbsoluteSize.X
	end
	task.spawn(function()
		local fadeOut = TweenInfo.new(Tuning.ShoveKeyOutSeconds * 2)
		if reduced then
			-- One ring that holds still, then fades once.
			local center, width = where()
			local frame, scale, strokes = ring(shoveGui, center, width, button.ZIndex - 1)
			scale.Scale = Tuning.RingStillScale
			local started = os.clock()
			while os.clock() - started < Tuning.ShovePromptSeconds and mine == token and not hasShoved do
				task.wait(Tuning.NearCheckSeconds)
			end
			for _, stroke in strokes do
				TweenService:Create(stroke, fadeOut, { Transparency = 1 }):Play()
			end
			task.delay(fadeOut.Time, function()
				frame:Destroy()
			end)
			return
		end
		local info = TweenInfo.new(Tuning.ShovePulseSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for _ = 1, WordlessCues.ringPulses(false) do
			if mine ~= token or hasShoved or not button.Visible or button.Parent ~= shoveGui then
				return
			end
			local center, width = where()
			local frame, scale, strokes = ring(shoveGui, center, width, button.ZIndex - 1)
			TweenService:Create(scale, info, { Scale = Tuning.RingGrowth }):Play()
			for _, stroke in strokes do
				TweenService:Create(stroke, info, { Transparency = 1 }):Play()
			end
			task.delay(Tuning.ShovePulseSeconds, function()
				frame:Destroy()
			end)
			task.wait(Tuning.ShovePulseEvery)
		end
	end)
	return true
end

-- PC and gamepad: a big key next to the shove's hand, popped in near the middle of the screen, below the
-- player's character.
local function showShoveKey(mine: number, gamepad: boolean): boolean
	local holder = Instance.new("Frame")
	holder.Name = "ShoveKeyCue"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, Tuning.ShoveKeyHeight)
	holder.Size = UDim2.fromOffset(Tuning.ShoveKeySize * 2.1, Tuning.ShoveKeySize)
	holder.BackgroundTransparency = 1
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = holder

	local key = UiKit.actionButton("Key", holder, if gamepad then "" else "F", SHOVE_WHITE)
	key.Interactable = false -- a picture of the key, not a button
	key.Active = false
	key.AutoButtonColor = false
	key.AnchorPoint = Vector2.new(0, 0.5)
	key.Position = UDim2.fromScale(0, 0.5)
	key.Size = UDim2.fromOffset(Tuning.ShoveKeySize, Tuning.ShoveKeySize)
	local keyCorner = key:FindFirstChildOfClass("UICorner")
	if keyCorner then
		keyCorner.CornerRadius = UiKit.RADIUS -- a keycap, not the round touch button
	end
	if gamepad then
		local image = Instance.new("ImageLabel")
		image.Name = "ButtonImage"
		image.BackgroundTransparency = 1
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.42)
		image.Size = UDim2.fromScale(0.7, 0.7)
		image.Image = UserInputService:GetImageForKeyCode(Enum.KeyCode.ButtonR2)
		image.Parent = key
	end

	local hand = UiKit.label("Hand", holder, 100)
	hand.Text = "✋"
	hand.AnchorPoint = Vector2.new(1, 0.5)
	hand.Position = UDim2.fromScale(1, 0.5)
	hand.Size = UDim2.fromOffset(Tuning.ShoveKeySize, Tuning.ShoveKeySize)
	holder.Parent = gui

	local reduced = GuiService.ReducedMotionEnabled
	if reduced then
		scale.Scale = 1
	else
		local pop = TweenInfo.new(Tuning.ShoveKeyInSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		TweenService:Create(scale, pop, { Scale = 1 }):Play()
	end
	-- Taps the key down and up, like a finger pressing it (UiKit's slab gradient).
	local found = key:FindFirstChild("Slab")
	local slab = if found and found:IsA("UIGradient") then found else nil
	task.spawn(function()
		local started = os.clock()
		while os.clock() - started < Tuning.ShovePromptSeconds and mine == token and not hasShoved do
			if slab and not reduced then
				slab.Offset = if slab.Offset == Vector2.zero then Vector2.new(0, UiKit.LIP * 0.7) else Vector2.zero
			end
			task.wait(Tuning.ShoveKeyTapSeconds)
		end
		local out = TweenInfo.new(Tuning.ShoveKeyOutSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(scale, out, { Scale = 0 }):Play()
		task.delay(out.Time, function()
			holder:Destroy()
		end)
	end)
	return true
end

-- Waits until someone is in shove reach, then shows the prompt once for this round. The round's prompt is
-- spent only once something is really on screen; while the button is hidden it keeps checking.
local function watchForShove(mine: number)
	while mine == token do
		local status = localPlayer:GetAttribute("RoundStatus")
		if WordlessCues.shouldPromptShove(cues, shoveShown, hasShoved, status, someoneInReach()) then
			local kind = WordlessCues.promptKind(UserInputService.PreferredInput)
			local shown = if kind == "Rings" then pulseShoveButton(mine) else showShoveKey(mine, kind == "Gamepad")
			if shown then
				shoveShown = true
				return
			end
		elseif shoveShown or hasShoved or not cues.shovePrompt then
			return
		end
		task.wait(Tuning.NearCheckSeconds)
	end
end

-- One cue at a time: the goal marker first, then the shove prompt.
local function runCues(mine: number)
	local goal = if cues.goalArrow then waitForGoal(mine) else nil
	if goal and mine == token then
		task.spawn(showGoal, mine, goal)
	end
	task.wait(WordlessCues.shoveDelay(goal ~= nil))
	if cues.shovePrompt and not hasShoved and mine == token then
		watchForShove(mine)
	end
end

local function onRoundState()
	local phase = state:GetAttribute("Phase")
	local status = localPlayer:GetAttribute("RoundStatus")
	local round = WordlessCues.observe(counter, phase, status)
	if cueRound and WordlessCues.cueEnds(phase, status) then
		token += 1 -- Playing ended or the player is out: every running cue cleans itself up
		cueRound = false
		cues = WordlessCues.forRound(0)
	end
	if round then
		token += 1
		cues = WordlessCues.forRound(round)
		cueRound = cues.goalArrow or cues.shovePrompt
		shoveShown = false
		if cueRound then
			task.spawn(runCues, token)
		end
	end
end

function WordlessCueController.start()
	task.spawn(function()
		gui = Instance.new("ScreenGui")
		gui.Name = "WordlessCues"
		gui.ResetOnSpawn = false
		gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.Parent = localPlayer:WaitForChild("PlayerGui")

		-- The player's own shove that hit someone, confirmed by the server: they know the button now.
		Remotes.ShoveFx.OnClientEvent:Connect(function(shoverUserId: unknown, hit: unknown)
			if WordlessCues.isCompetentShove(shoverUserId, hit, localPlayer.UserId) then
				hasShoved = true
			end
		end)

		state = ReplicatedStorage:WaitForChild("RoundState")
		state:GetAttributeChangedSignal("Phase"):Connect(onRoundState)
		localPlayer:GetAttributeChangedSignal("RoundStatus"):Connect(onRoundState)
		onRoundState()
	end)
end

return WordlessCueController
