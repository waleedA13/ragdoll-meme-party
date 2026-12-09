--!strict
-- Wordless round cues (#101): in a player's first rounds this session, show where to go and what to press
-- without words or sound (persona Zoey: can't read yet, plays muted; vault: captainamado "Invisible tutorials").
--   Round start: a bouncing yellow arrow from the player toward the round's goal, and the goal glows yellow
--   through walls, for a few seconds. Yellow means "do this" (Signature Colour Language, docs/UI-KIT.md).
--   First time another player is near: the touch shove button pulses a white ring, or on PC and gamepad a big
--   key (F, or the gamepad's R2 image) pops up next to the shove's hand. Once per round, never again after the
--   player's first shove.
-- Which cues a round gets, and how rounds are counted, is the pure rule src/shared/Onboarding/WordlessCues.luau.
-- Rounds are counted on this client from RoundState.Phase and Player.RoundStatus (both server-set), so no
-- remote and no server change. Cost: a few HandleAdornments and one Highlight for a few seconds, and a
-- 4-per-second distance check over the player list until the shove prompt has shown. No world scans.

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
local hasShoved = false
-- Bumped whenever a cue round starts or Playing ends; every running cue checks it and cleans itself up.
local token = 0
local gui: ScreenGui
local state: Instance

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The part tagged with the round's goal tag inside its own arena (Workspace.Arenas.<RoundId>).
local function findGoal(): BasePart?
	local roundId = state:GetAttribute("RoundId")
	local tag = WordlessCues.goalTag(roundId)
	if not tag or typeof(roundId) ~= "string" then
		return nil
	end
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = arenas and arenas:FindFirstChild(roundId)
	for _, tagged in CollectionService:GetTagged(tag) do
		if tagged:IsA("BasePart") and (arena == nil or tagged:IsDescendantOf(arena)) then
			return tagged
		end
	end
	return nil
end

-- One arrow piece: a yellow shape over a slightly bigger ink one, drawn on top of everything, like a sticker.
type Piece = { kind: "Shaft" | "Head", fill: HandleAdornment, ink: HandleAdornment }

local function piece(kind: "Shaft" | "Head", root: BasePart): Piece
	local function make(color: Color3, z: number): HandleAdornment
		local adornment: HandleAdornment = if kind == "Head"
			then Instance.new("ConeHandleAdornment")
			else Instance.new("CylinderHandleAdornment")
		adornment.Name = `GoalArrow{kind}`
		adornment.Color3 = color
		adornment.AlwaysOnTop = true
		adornment.ZIndex = z
		adornment.Adornee = root
		adornment.Parent = gui
		return adornment
	end
	return { kind = kind, ink = make(INK, 1), fill = make(GOAL_YELLOW, 2) }
end

-- Sizes a piece at `scale` (0 to 1, for the pop-in) and places it at `at` (relative to the root).
local function placePiece(p: Piece, root: BasePart, at: CFrame, scale: number, transparency: number)
	local length = if p.kind == "Head" then Tuning.ArrowHeadLength else Tuning.ArrowShaftLength
	local radius = if p.kind == "Head" then Tuning.ArrowHeadRadius else Tuning.ArrowShaftRadius
	for _, layer in { p.ink, p.fill } do
		local grow = if layer == p.ink then Tuning.ArrowOutline else 0
		if layer.Adornee ~= root then
			layer.Adornee = root
		end
		if layer:IsA("ConeHandleAdornment") then
			layer.Height = (length + grow * 2) * scale
			layer.Radius = (radius + grow) * scale
			-- A cone's base sits at its CFrame and its tip along +Z; pull the ink back so its outline shows on
			-- every side.
			layer.CFrame = at * CFrame.new(0, 0, -grow * scale)
		elseif layer:IsA("CylinderHandleAdornment") then
			layer.Height = (length + grow * 2) * scale
			layer.Radius = (radius + grow) * scale
			layer.CFrame = at
		end
		layer.Transparency = transparency
	end
end

local function easeOutBack(t: number): number
	local c = 1.70158
	local u = t - 1
	return 1 + (c + 1) * u * u * u + c * u * u
end

-- Round start: an arrow floating just ahead of the player, pointing at the goal, and the goal glowing.
local function showGoal(mine: number)
	local goal = findGoal()
	if not goal then
		return
	end
	local reduced = GuiService.ReducedMotionEnabled

	local glow = Instance.new("Highlight")
	glow.Name = "GoalGlow"
	glow.Adornee = goal
	glow.FillColor = GOAL_YELLOW
	glow.OutlineColor = GOAL_YELLOW
	glow.FillTransparency = 0.35
	glow.OutlineTransparency = 0
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.Parent = goal
	if not reduced then
		TweenService:Create(
			glow,
			TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ FillTransparency = 0.75 }
		):Play()
	end

	local shaft: Piece? = nil
	local head: Piece? = nil
	local started = os.clock()
	local connection: RBXScriptConnection
	local function finish()
		connection:Disconnect()
		for _, p in { shaft, head } do
			if p then
				p.fill:Destroy()
				p.ink:Destroy()
			end
		end
		TweenService:Create(glow, TweenInfo.new(0.4), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
		task.delay(0.45, function()
			glow:Destroy()
		end)
	end
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		local root = rootOf(localPlayer.Character)
		if mine ~= token or t >= Tuning.ArrowSeconds or not goal:IsDescendantOf(Workspace) then
			finish()
			return
		end
		if not root then
			return -- respawning: wait for the new character
		end
		local from = root.Position + Vector3.new(0, Tuning.ArrowHeight, 0)
		local toGoal = goal.Position - from
		if toGoal.Magnitude < Tuning.ArrowLead * 2 then
			finish() -- already there
			return
		end
		local direction = toGoal.Unit
		-- Pops in with an overshoot, bounces toward the goal, fades out over the last 0.4 s.
		local scale = if reduced then 1 else easeOutBack(math.min(t / 0.3, 1))
		local bounce = if reduced then 0 else math.abs(math.sin(t * math.pi * Tuning.ArrowBouncesPerSecond))
		local transparency = math.clamp((t - (Tuning.ArrowSeconds - 0.4)) / 0.4, 0, 1)
		local base = from + direction * (Tuning.ArrowLead + bounce * Tuning.ArrowBounceStuds)
		local world = CFrame.lookAt(base, base + direction)
		local relative = root.CFrame:ToObjectSpace(world)
		shaft = shaft or piece("Shaft", root)
		head = head or piece("Head", root)
		local shaftLength = Tuning.ArrowShaftLength * scale
		placePiece(shaft :: Piece, root, relative * CFrame.new(0, 0, -shaftLength / 2), scale, transparency)
		placePiece(head :: Piece, root, relative * CFrame.new(0, 0, -shaftLength), scale, transparency)
	end)
end

-- Distance to the nearest other player still in the round, or nil.
local function nearestOther(): number?
	local root = rootOf(localPlayer.Character)
	if not root then
		return nil
	end
	local nearest: number? = nil
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer and player:GetAttribute("RoundStatus") == "Alive" then
			local other = rootOf(player.Character)
			if other then
				local distance = (other.Position - root.Position).Magnitude
				if nearest == nil or distance < nearest then
					nearest = distance
				end
			end
		end
	end
	return nearest
end

-- Touch: a white ring that pulses out of the shove button (ShoveController's, PlayerGui.Shove.ShoveButton).
-- The ring is the button's own child, so it follows the button wherever it moves.
local function pulseShoveButton(mine: number)
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local shoveGui = playerGui and playerGui:FindFirstChild("Shove")
	local button = shoveGui and shoveGui:FindFirstChild("ShoveButton")
	if not button or not button:IsA("GuiObject") or not button.Visible then
		return
	end
	local reduced = GuiService.ReducedMotionEnabled
	for pulse = 1, Tuning.ShovePulses do
		if mine ~= token or hasShoved then
			return
		end
		local ring = Instance.new("Frame")
		ring.Name = "CueRing"
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromScale(1, 1)
		ring.BackgroundTransparency = 1
		ring.Interactable = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ring
		local ink = Instance.new("UIStroke")
		ink.Color = INK
		ink.Thickness = 9
		ink.Parent = ring
		local white = Instance.new("Frame") -- the white ring sits on the ink one, so it reads on any background
		white.BackgroundTransparency = 1
		white.Size = UDim2.fromScale(1, 1)
		local whiteCorner = corner:Clone()
		whiteCorner.Parent = white
		local stroke = Instance.new("UIStroke")
		stroke.Color = SHOVE_WHITE
		stroke.Thickness = 5
		stroke.Parent = white
		white.Parent = ring
		local scale = Instance.new("UIScale")
		scale.Parent = ring
		ring.Parent = button
		local info = TweenInfo.new(Tuning.ShovePulseSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		if not reduced then
			TweenService:Create(scale, info, { Scale = 1.7 }):Play()
		end
		TweenService:Create(ink, info, { Transparency = 1 }):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		task.delay(Tuning.ShovePulseSeconds, function()
			ring:Destroy()
		end)
		task.wait(Tuning.ShovePulseSeconds * (if pulse < Tuning.ShovePulses then 0.8 else 1))
	end
end

-- PC and gamepad: a big key next to the shove's hand, popped in near the middle of the screen, below the
-- player's character.
local function showShoveKey(mine: number)
	local holder = Instance.new("Frame")
	holder.Name = "ShoveKeyCue"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, Tuning.ShoveKeyHeight)
	holder.Size = UDim2.fromOffset(Tuning.ShoveKeySize * 2.1, Tuning.ShoveKeySize)
	holder.BackgroundTransparency = 1
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = holder

	local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	local key = UiKit.actionButton("Key", holder, if gamepad then "" else "F", SHOVE_WHITE)
	key.Interactable = false -- a picture of the key, not a button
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
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end
	-- Taps the key down and up, like a finger pressing it.
	local slab = key:FindFirstChild("Slab") :: UIGradient?
	local started = os.clock()
	while os.clock() - started < Tuning.ShovePromptSeconds and mine == token and not hasShoved do
		if slab and not reduced then
			slab.Offset = if slab.Offset == Vector2.zero then Vector2.new(0, UiKit.LIP * 0.7) else Vector2.zero
		end
		task.wait(0.35)
	end
	TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
		:Play()
	task.delay(0.2, function()
		holder:Destroy()
	end)
end

-- Waits for another player to come near, then shows the prompt once for this round.
local function watchForShove(mine: number)
	task.wait(Tuning.ShoveAfterSeconds) -- one cue at a time: the goal arrow goes first
	while mine == token do
		if WordlessCues.shouldPromptShove(cues, shoveShown, hasShoved, nearestOther()) then
			shoveShown = true
			if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
				pulseShoveButton(mine)
			else
				showShoveKey(mine)
			end
			return
		end
		if shoveShown or hasShoved or not cues.shovePrompt then
			return
		end
		task.wait(Tuning.NearCheckSeconds)
	end
end

local function onRoundState()
	local phase = state:GetAttribute("Phase")
	local round = WordlessCues.observe(counter, phase, localPlayer:GetAttribute("RoundStatus"))
	if phase ~= "Playing" and cues.goalArrow then
		token += 1 -- Playing ended: every running cue cleans itself up
		cues = WordlessCues.forRound(0)
	end
	if round then
		token += 1
		cues = WordlessCues.forRound(round)
		shoveShown = false
		if cues.goalArrow then
			task.spawn(showGoal, token)
		end
		if cues.shovePrompt and not hasShoved then
			task.spawn(watchForShove, token)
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

		-- The player's own shove, confirmed by the server (a whiff counts): they know the button now.
		Remotes.ShoveFx.OnClientEvent:Connect(function(shoverUserId: unknown)
			if shoverUserId == localPlayer.UserId then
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
