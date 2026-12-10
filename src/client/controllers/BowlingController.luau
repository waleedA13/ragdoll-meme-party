--!strict
-- Ragdoll Bowling on the client (#68): the wave counter, ball feedback and the STRIKE moment.
-- Reads only what the server sets (#65, PR #177): RoundState.BowlingWave (nil when the round isn't running) and
-- BowlingNextWaveAt; balls tagged BowlingBall with their Hits and CurveSign attributes; the local character's
-- Ragdolled attribute and the local player's RoundStatusReason; Remotes.BowlingStrike(hitCount, position); the
-- arena's Lane, BallSpawns and Spawns. Sends nothing.
--   Wave counter: a googly ball icon and one pip per wave (icons first, "2/6" second); 3 s before a wave, dots
--     count down, each second bigger and hotter; a new wave pops "ball x N", with a curve mark on curving waves.
--   Balls: a violet trail on each tagged ball (they can stream in late or out early), and on a curving ball,
--     chevrons pointing the way it will curve. A hit is a ball's Hits going up: a burst at the ball toward the
--     nearest character. Your own hit (your ragdoll within HitWindow of a Hits rise, with no distance test) gets
--     a bigger burst and a short shake. A ball's second hit, short of a strike, pops a small "x2".
--   Knocked off the lane ("LaneOut"): a picture and "Off the lane!" under the ELIMINATED banner.
--   Strike: a STRIKE banner with pins that pops with overshoot and grows with the ball's Hits, a burst, and a
--     client-only slow-motion camera: an overlay on the player's own camera (no CameraType switch) that frames
--     the strike position from the side and blends back (rules and maths in Shared.Bowling.BowlingView). The game
--     never slows down. Strikes are limited (MinGapSeconds, CooldownSeconds).
-- Camera safety: the overlay is put on after every other camera step (Camera + 3) and taken off before any
--   (Camera - 3), so nothing reads it back. It stops at once when the round ends, the local character dies or
--   is removed, or stop() runs. A player still in danger keeps control (FOV kick only). Reduce Motion: no camera
--   move, no shake, no FOV change, and UI pieces appear without a pop. Facing up the lane at round start is
--   CourseCameraController's job (the Bowling course in CourseCameraRules), so one controller turns the camera.
-- Sounds go through the sound kit (Sfx) by name, only once SoundManifest has a def for the name (none yet, owed):
--   BowlingRoll, BowlingHit, BowlingStrike, BowlingWave.
-- Spec (pure parts): tests/unit/shared/Bowling/BowlingView.spec.luau

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local BowlingFxConfig = require(ReplicatedStorage.Shared.Bowling.BowlingFxConfig)
local BowlingRules = require(ReplicatedStorage.Shared.Rounds.Bowling.BowlingRules)
local BowlingView = require(ReplicatedStorage.Shared.Bowling.BowlingView)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RoundDefinitions = require(ReplicatedStorage.Shared.Round.RoundDefinitions)
local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CameraShake = require(script.Parent.Parent.vfx.CameraShake)
local ImpactBurst = require(script.Parent.Parent.vfx.ImpactBurst)
local UiKit = require(script.Parent.Parent.ui.UiKit)

local BowlingController = {}

local FX = BowlingFxConfig
local SHOT = FX.Shot
local TAG = "BowlingBall"
local UNDO_STEP = "BowlingStrikeCameraUndo"
local APPLY_STEP = "BowlingStrikeCamera"
local BACK_OUT = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local DOUBLE_SECONDS = 0.9
local BEAT_COLORS = { FX.Colors.Strike, FX.Colors.CountOrange, FX.Colors.Danger }

local localPlayer = Players.LocalPlayer
local duration = Config.Round.RoundSeconds
for _, def in RoundDefinitions do
	if def.id == "Bowling" then
		duration = def.durationSeconds or duration
	end
end

-- A Bowling sound through the kit, only once SoundManifest has a def for it, so nothing warns or is made here.
local function playSound(name: string, at: Sfx.Target?)
	if SoundManifest.Defs[name] then
		Sfx.play(name, at)
	end
end

-------------------------------------------------------------------------------
-- HUD
-------------------------------------------------------------------------------
local function circle(name: string, parent: Instance, size: UDim2, color: Color3, position: UDim2?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = position or UDim2.fromScale(0.5, 0.5)
	frame.BackgroundColor3 = color
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	frame.Parent = parent
	return frame
end

local function outline(frame: GuiObject, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = thickness
	stroke.Color = UiKit.Colors.Ink
	stroke.Parent = frame
end

local function bar(name: string, parent: Instance, size: UDim2, position: UDim2, rotation: number, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = size
	frame.Position = position
	frame.Rotation = rotation
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

-- The googly ball, drawn in UI: a violet circle with two white eyes and cross-eyed pupils.
local function ballIcon(name: string, parent: Instance, px: number): Frame
	local ball = circle(name, parent, UDim2.fromOffset(px, px), FX.Colors.Ball)
	outline(ball, 2)
	for _, side in { -1, 1 } do
		local eye = circle("Eye", ball, UDim2.fromScale(0.36, 0.36), Color3.new(1, 1, 1))
		eye.Position = UDim2.fromScale(0.5 + side * 0.2, 0.4)
		circle("Pupil", eye, UDim2.fromScale(0.5, 0.5), UiKit.Colors.Ink, UDim2.fromScale(0.5 - side * 0.15, 0.6))
	end
	Instance.new("UIScale").Parent = ball
	return ball
end

-- A chevron pointing right, from two bars, centred at x (0..1) of `parent`.
local function chevron(parent: Instance, x: number)
	for _, side in { -1, 1 } do
		local arm = bar(
			"Arm",
			parent,
			UDim2.fromScale(0.3, 0.18),
			UDim2.fromScale(x, 0.5 + side * 0.16),
			side * 45,
			FX.Colors.Danger
		)
		outline(arm, 2)
	end
end

-- The curve mark for curving waves: the top half of a ring with a head on its right end.
local function curveMark(parent: Instance, px: number): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Curve"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Size = UDim2.fromOffset(px, px * 0.55)
	holder.BackgroundTransparency = 1
	holder.ClipsDescendants = true
	holder.Parent = parent
	local ring =
		circle("Ring", holder, UDim2.fromOffset(px * 0.8, px * 0.8), Color3.new(1, 1, 1), UDim2.fromScale(0.5, 1))
	ring.BackgroundTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = px * 0.12
	stroke.Color = FX.Colors.Danger
	stroke.Parent = ring
	outline(
		bar("Head", holder, UDim2.fromOffset(px * 0.26, px * 0.26), UDim2.fromScale(0.9, 0.78), 45, FX.Colors.Danger),
		2
	)
	return holder
end

-- Every popping piece gets its UIScale when it's built.
local function scaleOf(object: GuiObject): UIScale
	return object:FindFirstChildOfClass("UIScale") :: UIScale -- lihfolk-ignore: findfirstchild-chain (built with one)
end

-- Shows a piece with an overshoot pop; under Reduce Motion it just appears at its size.
local function pop(object: GuiObject, scale: number)
	local uiScale = scaleOf(object)
	object.Visible = true
	if GuiService.ReducedMotionEnabled then
		uiScale.Scale = scale
		return
	end
	uiScale.Scale = scale * 0.3
	TweenService:Create(uiScale, BACK_OUT, { Scale = scale }):Play()
end

-- Hides a piece: a quick shrink, or at once under Reduce Motion. `still` says whether it should still go.
local function hide(object: GuiObject, still: () -> boolean)
	if GuiService.ReducedMotionEnabled then
		object.Visible = false
		return
	end
	local shrink = TweenService:Create(scaleOf(object), QUICK, { Scale = 0 })
	shrink.Completed:Once(function()
		if still() then
			object.Visible = false
		end
	end)
	shrink:Play()
end

type Hud = {
	gui: ScreenGui,
	counter: Frame,
	icon: Frame,
	pips: { Frame },
	waveText: TextLabel,
	dots: { Frame },
	wavePop: Frame,
	wavePopText: TextLabel,
	wavePopCurve: Frame,
	banner: Frame,
	bannerText: TextLabel,
	pins: Frame,
	double: TextLabel,
	laneOut: Frame,
}

local function buildHud(): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "BowlingHud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- same as RoundHud, so the counter lines up under its pill
	gui.DisplayOrder = 6
	gui.Enabled = false

	local pip = FX.Wave.PipSize
	local dotPx = FX.Wave.DotSize
	local counter = Instance.new("Frame")
	counter.Name = "WaveCounter"
	counter.AnchorPoint = Vector2.new(0.5, 0)
	counter.Size = UDim2.fromOffset(pip * 2 + Config.Bowling.WaveCount * (pip + 6) + 56, pip * 2 + dotPx + 12)
	counter.BackgroundTransparency = 1
	counter.Parent = gui
	local row = UiKit.panel("Row", counter)
	row.Size = UDim2.new(1, 0, 0, pip * 2)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	local icon = ballIcon("Icon", row, pip * 1.6)
	icon.LayoutOrder = 0
	local pips = {}
	for i = 1, Config.Bowling.WaveCount do
		local dot = circle(`Pip{i}`, row, UDim2.fromOffset(pip, pip), UiKit.Colors.PanelLight)
		dot.LayoutOrder = i
		outline(dot, 2)
		Instance.new("UIScale").Parent = dot
		table.insert(pips, dot)
	end
	local waveText = UiKit.label("Wave", row, 22)
	waveText.Size = UDim2.fromOffset(44, pip)
	waveText.LayoutOrder = 99

	-- Countdown dots under the row: one per second left before the next wave.
	local dots = {}
	for i = 1, math.ceil(FX.Wave.WarnSeconds) do
		local dot = circle(`Dot{i}`, counter, UDim2.fromOffset(dotPx, dotPx), FX.Colors.Strike)
		dot.Position = UDim2.new(0.5, (i - (FX.Wave.WarnSeconds + 1) / 2) * (dotPx + 8), 0, pip * 2 + 6 + dotPx / 2)
		outline(dot, 2)
		dot.Visible = false
		table.insert(dots, dot)
	end

	-- New wave: a big ball icon and "x N" (how many balls this wave), wordless, above the tunnel mouth.
	local wavePop = Instance.new("Frame")
	wavePop.Name = "WavePop"
	wavePop.AnchorPoint = Vector2.new(0.5, 0.5)
	wavePop.Position = UDim2.fromScale(0.5, 0.22)
	wavePop.Size = UDim2.fromOffset(260, 90)
	wavePop.BackgroundTransparency = 1
	wavePop.Visible = false
	Instance.new("UIScale").Parent = wavePop
	ballIcon("Icon", wavePop, 80).Position = UDim2.fromScale(0.2, 0.5)
	local wavePopText = UiKit.label("Count", wavePop, 64)
	wavePopText.AnchorPoint = Vector2.new(0, 0.5)
	wavePopText.Position = UDim2.fromScale(0.38, 0.5)
	wavePopText.Size = UDim2.fromScale(0.36, 0.8)
	local wavePopCurve = curveMark(wavePop, 56)
	wavePopCurve.Position = UDim2.fromScale(0.86, 0.5)
	wavePop.Parent = gui

	-- STRIKE banner with a row of pins (one per player hit) under it, above the ELIMINATED banner (0.31 to 0.49).
	local banner = Instance.new("Frame")
	banner.Name = "Strike"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.2)
	banner.Size = UDim2.fromScale(0.8, 0.2)
	banner.BackgroundTransparency = 1
	banner.Visible = false
	Instance.new("UIScale").Parent = banner
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(900, 260)
	size.Parent = banner
	local bannerText = UiKit.label("Text", banner, 140)
	bannerText.Size = UDim2.fromScale(1, 0.68)
	bannerText.TextColor3 = FX.Colors.Strike
	local pins = Instance.new("Frame")
	pins.Name = "Pins"
	pins.Position = UDim2.fromScale(0, 0.7)
	pins.Size = UDim2.fromScale(1, 0.3)
	pins.BackgroundTransparency = 1
	local pinLayout = layout:Clone()
	pinLayout.Parent = pins
	pins.Parent = banner
	banner.Parent = gui

	-- A ball's second hit (short of a strike): a small yellow "x2", no camera.
	local double = UiKit.label("Double", gui, 72)
	double.AnchorPoint = Vector2.new(0.5, 0.5)
	double.Position = UDim2.fromScale(0.5, 0.22)
	double.Size = UDim2.fromOffset(160, 80)
	double.TextColor3 = FX.Colors.Strike
	double.Text = "x2"
	double.Visible = false
	Instance.new("UIScale").Parent = double

	-- Knocked off the lane, under the ELIMINATED banner (SpectateController, 0.31 to 0.49): a figure past a
	-- red-orange edge bar, then the words.
	local laneOut = Instance.new("Frame")
	laneOut.Name = "LaneOut"
	laneOut.AnchorPoint = Vector2.new(0.5, 0.5)
	laneOut.Position = UDim2.fromScale(0.5, 0.56)
	laneOut.Size = UDim2.fromOffset(420, 72)
	laneOut.BackgroundTransparency = 1
	laneOut.Visible = false
	Instance.new("UIScale").Parent = laneOut
	local picture = Instance.new("Frame")
	picture.Name = "Picture"
	picture.Size = UDim2.fromOffset(72, 72)
	picture.BackgroundTransparency = 1
	picture.Parent = laneOut
	outline(bar("Edge", picture, UDim2.fromOffset(10, 64), UDim2.fromScale(0.3, 0.5), 0, FX.Colors.Danger), 2)
	local figure = Instance.new("Frame")
	figure.Name = "Figure"
	figure.AnchorPoint = Vector2.new(0.5, 0.5)
	figure.Size = UDim2.fromOffset(30, 56)
	figure.Position = UDim2.fromScale(0.72, 0.55)
	figure.Rotation = 30
	figure.BackgroundTransparency = 1
	figure.Parent = picture
	outline(circle("Head", figure, UDim2.fromOffset(18, 18), Color3.new(1, 1, 1), UDim2.new(0.5, 0, 0, 9)), 2)
	outline(bar("Body", figure, UDim2.fromOffset(12, 32), UDim2.new(0.5, 0, 0, 36), 0, Color3.new(1, 1, 1)), 2)
	local words = UiKit.label("Words", laneOut, 48)
	words.Position = UDim2.fromOffset(84, 0)
	words.Size = UDim2.new(1, -84, 1, 0)
	words.TextColor3 = FX.Colors.Danger
	words.Text = "Off the lane!"
	laneOut.Parent = gui

	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	return {
		gui = gui,
		counter = counter,
		icon = icon,
		pips = pips,
		waveText = waveText,
		dots = dots,
		wavePop = wavePop,
		wavePopText = wavePopText,
		wavePopCurve = wavePopCurve,
		banner = banner,
		bannerText = bannerText,
		pins = pins,
		double = double,
		laneOut = laneOut,
	}
end

local hud: Hud? = nil

local function placeCounter()
	if hud then
		hud.counter.Position = UDim2.new(0.5, 0, 0, BowlingView.counterTop(hud.gui.AbsoluteSize.Y, FX.Wave.PillGap))
	end
end

local function showPips(wave: number)
	local h = hud :: Hud
	for i, s in BowlingView.pipStates(#h.pips, wave) do
		local dot = h.pips[i]
		dot.BackgroundColor3 = if s == "Live"
			then FX.Colors.Ball
			elseif s == "Done" then UiKit.Colors.Accent
			else UiKit.Colors.PanelLight
		if s == "Live" then
			pop(dot, 1.25)
		else
			scaleOf(dot).Scale = 1
		end
	end
	h.waveText.Text = `{wave}/{#h.pips}`
end

local bannerToken = 0
local bannerUntil = 0 -- os.clock() until which the STRIKE banner is up

local function drawBanner(tier: BowlingView.Tier)
	local h = hud :: Hud
	h.bannerText.Text = if tier.mega then "MEGA STRIKE!" else "STRIKE!"
	h.bannerText.TextColor3 = if tier.mega then Color3.new(1, 1, 1) else FX.Colors.Strike
	for _, child in h.pins:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for i = 1, tier.pins do
		local pin = Instance.new("Frame")
		pin.Name = `Pin{i}`
		pin.Size = UDim2.new(0, 26, 1, 0)
		pin.BackgroundColor3 = FX.Colors.Pin
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = pin
		outline(pin, 3)
		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.fromScale(1, 0.12)
		stripe.Position = UDim2.fromScale(0, 0.28)
		stripe.BorderSizePixel = 0
		stripe.BackgroundColor3 = FX.Colors.PinStripe
		stripe.Parent = pin
		pin.LayoutOrder = i
		pin.Parent = h.pins
	end
end

local function showStrike(tier: BowlingView.Tier)
	local h = hud :: Hud
	bannerToken += 1
	bannerUntil = os.clock() + FX.Strike.BannerSeconds
	local mine = bannerToken
	drawBanner(tier)
	h.double.Visible = false
	h.banner.Rotation = if GuiService.ReducedMotionEnabled then 0 elseif tier.pins % 2 == 0 then -4 else 4
	pop(h.banner, tier.scale)
	task.delay(FX.Strike.BannerSeconds, function()
		if bannerToken == mine then
			hide(h.banner, function()
				return bannerToken == mine
			end)
		end
	end)
end

local doubleToken = 0
local function showDouble()
	local h = hud :: Hud
	doubleToken += 1
	local mine = doubleToken
	pop(h.double, 0.7)
	task.delay(DOUBLE_SECONDS, function()
		if doubleToken == mine then
			h.double.Visible = false
		end
	end)
end

-------------------------------------------------------------------------------
-- Lane (what the arena says about direction and length)
-------------------------------------------------------------------------------
local function arena(): Instance?
	local arenas = Workspace:FindFirstChild("Arenas")
	return arenas and arenas:FindFirstChild("Bowling")
end

local function centroid(folder: Instance?): Vector3?
	if not folder then
		return nil
	end
	local sum, n = Vector3.zero, 0
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") then
			sum += child.Position
			n += 1
		end
	end
	return if n > 0 then sum / n else nil
end

-- The lane part, which way balls roll (from the ball end to the pin end, as the server does) and the lane's
-- bounds along it. The built arena is Persistent; a lane that hasn't streamed in gives world axes and no bounds.
local function laneInfo(): (BasePart?, Vector3, BowlingView.LaneBounds?)
	local a = arena()
	local lane = a and a:FindFirstChild("Lane")
	if not lane or not lane:IsA("BasePart") then
		return nil, Vector3.zAxis, nil
	end
	local look = lane.CFrame.LookVector
	local fallback = Vector3.new(look.X, 0, look.Z)
	fallback = if fallback.Magnitude > 1e-3 then fallback.Unit else Vector3.zAxis
	local dir = BowlingView.laneDirection(
		centroid((a :: Instance):FindFirstChild("BallSpawns")),
		centroid((a :: Instance):FindFirstChild("Spawns")),
		fallback
	)
	local cf = lane.CFrame
	local half = math.abs(dir:Dot(cf.RightVector)) * lane.Size.X / 2
		+ math.abs(dir:Dot(cf.UpVector)) * lane.Size.Y / 2
		+ math.abs(dir:Dot(cf.LookVector)) * lane.Size.Z / 2
	return lane, dir, { center = lane.Position, halfLength = half }
end

-------------------------------------------------------------------------------
-- Strike camera (overlay; see header)
-------------------------------------------------------------------------------
local shot = BowlingView.newShot()
local kickAt: number? = nil
local kickFov = 0
local shotRoll = Vector3.zAxis
local shotLane: BowlingView.LaneBounds? = nil
local strikeBall: BasePart? = nil
local strikeCount = 0
local cameraBound = false
local applied = false
local savedCFrame = CFrame.identity
local savedFov = 70
local balls: { [BasePart]: { Instance } } = {}
local ballCount = 0

local function shotMode(): BowlingView.Mode
	local character = localPlayer.Character
	local danger = BowlingView.inDanger(
		localPlayer:GetAttribute("RoundStatus"),
		character and character:GetAttribute("Ragdolled"),
		ballCount
	)
	return BowlingView.shotMode(GuiService.ReducedMotionEnabled, danger)
end

local function undoCamera()
	local camera = Workspace.CurrentCamera
	if applied and camera then
		camera.CFrame = savedCFrame
		camera.FieldOfView = savedFov
	end
	applied = false
end

local function unbindCamera()
	undoCamera()
	if cameraBound then
		cameraBound = false
		RunService:UnbindFromRenderStep(UNDO_STEP)
		RunService:UnbindFromRenderStep(APPLY_STEP)
	end
end

local function idle(now: number): boolean
	return not shot.active and not (kickAt ~= nil and now - kickAt < FX.Strike.KickSeconds)
end

local function applyCamera(dt: number)
	local camera = Workspace.CurrentCamera
	local now = os.clock()
	local mode: BowlingView.Mode = shotMode()
	if mode == "None" then
		-- Reduce Motion (also turned on mid-shot): the player's camera at once, no blend.
		BowlingView.reset(shot)
		kickAt = nil
	elseif mode == "Punch" and shot.active then
		BowlingView.release(shot, SHOT, true)
	end
	BowlingView.step(shot, SHOT, now, dt)
	local w = BowlingView.weight(shot)
	local fov = BowlingView.fovOffset(shot, SHOT, now, kickFov, kickAt, FX.Strike.KickSeconds)
	if not camera or (w <= 0 and fov == 0) then
		if idle(now) then
			-- Not from inside a render step; a strike in the meantime keeps it bound.
			task.defer(function()
				if idle(os.clock()) then
					unbindCamera()
				end
			end)
		end
		return
	end
	savedCFrame = camera.CFrame
	savedFov = camera.FieldOfView
	applied = true
	if w > 0 then
		camera.CFrame = savedCFrame:Lerp(BowlingView.shotFrame(shot.aim, shotRoll, shot.progress, SHOT, shotLane), w)
	end
	camera.FieldOfView = math.clamp(savedFov + fov, 20, 110)
end

local function bindCamera()
	if cameraBound then
		return
	end
	cameraBound = true
	RunService:BindToRenderStep(UNDO_STEP, Enum.RenderPriority.Camera.Value - 3, undoCamera)
	RunService:BindToRenderStep(APPLY_STEP, Enum.RenderPriority.Camera.Value + 3, applyCamera)
end

-- Hands the camera straight back: round over, character gone, controller stopped.
local function stopShot()
	BowlingView.reset(shot)
	kickAt = nil
	strikeBall = nil
	unbindCamera()
end

-------------------------------------------------------------------------------
-- Session: everything that runs only while BowlingWave is set
-------------------------------------------------------------------------------
type Marker = { gui: BillboardGui, arrows: Frame, sign: number }

local hitConnections: { [BasePart]: RBXScriptConnection } = {}
local hitsSeen: { [BasePart]: number } = {}
local markers: { [BasePart]: Marker } = {}
local sessionConnections: { RBXScriptConnection } = {}
local ragdollConnection: RBXScriptConnection? = nil
local running = false
local lastWave: number? = nil
local laneOutToken = 0
local lastHitAt: number? = nil -- os.clock() of the last Hits rise on any ball
local lastHitBall: BasePart? = nil
local ownRagdollAt: number? = nil -- os.clock() of the local character's last ragdoll not yet paired with a hit
local ownHitAt = -math.huge

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Your own hit: the burst on you (never a distance test) and a short shake.
local function ownHit(ball: BasePart)
	local now = os.clock()
	if now - ownHitAt < FX.Ball.HitWindow * 2 then
		return
	end
	ownHitAt = now
	ownRagdollAt = nil
	local root = rootOf(localPlayer)
	local at = if root then root.Position else ball.Position
	local away = at - ball.Position
	local normal = if away.Magnitude > 1e-3 then away.Unit else Vector3.yAxis
	ImpactBurst.play(at, normal, { palette = "shove", scale = FX.Ball.OwnImpactScale, important = true })
	if not GuiService.ReducedMotionEnabled then
		CameraShake.shake(FX.Ball.OwnShake, FX.Ball.OwnShakeSeconds, { position = at })
	end
	playSound("BowlingHit", ball)
end

-- Another player's hit: a burst on the ball's surface toward the nearest character (the side only).
local function otherHit(ball: BasePart)
	local best: Vector3? = nil
	local bestDistance = math.huge
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root then
			local distance = (root.Position - ball.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = root.Position, distance
			end
		end
	end
	local away = if best then best - ball.Position else Vector3.yAxis
	local normal = if away.Magnitude > 1e-3 then away.Unit else Vector3.yAxis
	ImpactBurst.play(ball.Position + normal * ball.Size.Y / 2, normal, {
		palette = "shove",
		scale = FX.Ball.ImpactScale,
	})
	playSound("BowlingHit", ball)
end

-- A ball's Hits went up: the server counted a landed hit.
local function onHitsChanged(ball: BasePart)
	local n = BowlingView.ballHits(ball:GetAttribute("Hits"))
	local before = hitsSeen[ball] or 0
	hitsSeen[ball] = n
	if n <= before then
		return
	end
	local now = os.clock()
	lastHitAt, lastHitBall = now, ball
	if BowlingView.hitPair(ownRagdollAt, now, FX.Ball.HitWindow) then
		ownHit(ball)
	else
		otherHit(ball)
	end
	-- The server's Hits keeps climbing after the strike fires: the banner grows with it while it's up.
	if ball == strikeBall and now < bannerUntil and n > strikeCount then
		strikeCount = n
		showStrike(BowlingView.strikeTier(FX, n))
	elseif BowlingView.doubleHit(n) and now >= bannerUntil then
		showDouble()
	end
end

local function onOwnRagdoll()
	local character = localPlayer.Character
	if not running or not character or character:GetAttribute("Ragdolled") ~= true then
		return
	end
	local now = os.clock()
	local ball = lastHitBall
	if ball and BowlingView.hitPair(now, lastHitAt, FX.Ball.HitWindow) then
		ownHit(ball)
	else
		ownRagdollAt = now
	end
end

local function watchOwnCharacter(character: Model)
	if ragdollConnection then
		ragdollConnection:Disconnect()
	end
	ragdollConnection = character:GetAttributeChangedSignal("Ragdolled"):Connect(onOwnRagdoll)
end

-- Chevrons over a curving ball, pointing the way it will curve (turned to match the camera in tickCountdown).
local function addMarker(part: BasePart, sign: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "CurveMarker"
	gui.Size = UDim2.fromScale(8, 4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + 3, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	local arrows = Instance.new("Frame")
	arrows.Name = "Arrows"
	arrows.AnchorPoint = Vector2.new(0.5, 0.5)
	arrows.Position = UDim2.fromScale(0.5, 0.5)
	arrows.Size = UDim2.fromScale(1, 1)
	arrows.BackgroundTransparency = 1
	arrows.Parent = gui
	chevron(arrows, 0.35)
	chevron(arrows, 0.65)
	gui.Parent = part
	markers[part] = { gui = gui, arrows = arrows, sign = sign }
end

local function onBallAdded(instance: Instance)
	if not running or not instance:IsA("BasePart") or balls[instance] or not instance:IsDescendantOf(Workspace) then
		return
	end
	local part = instance :: BasePart
	local _, roll = laneInfo()
	-- The trail hangs on the ball's axle (across the roll), which keeps still while it spins.
	local across = Vector3.new(-roll.Z, 0, roll.X)
	local axle = part.CFrame:VectorToObjectSpace(across) * (part.Size.Y * 0.35)
	local a0 = Instance.new("Attachment")
	a0.Position = axle
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = -axle
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = FX.Ball.TrailSeconds
	trail.Color = ColorSequence.new(FX.Colors.Ball, Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.LightEmission = 0.3
	trail.Parent = part
	balls[part] = { a0, a1, trail }
	ballCount += 1
	local sign = part:GetAttribute("CurveSign")
	if typeof(sign) == "number" and (sign == 1 or sign == -1) then
		addMarker(part, sign)
	end
	hitsSeen[part] = BowlingView.ballHits(part:GetAttribute("Hits"))
	hitConnections[part] = part:GetAttributeChangedSignal("Hits"):Connect(function()
		onHitsChanged(part)
	end)
	playSound("BowlingRoll", part)
end

local function onBallRemoved(instance: Instance)
	local part = instance :: BasePart
	local made = balls[part]
	if made then
		for _, thing in made do
			thing:Destroy()
		end
		balls[part] = nil
		ballCount -= 1
	end
	local marker = markers[part]
	if marker then
		marker.gui:Destroy()
		markers[part] = nil
	end
	local hitConnection = hitConnections[part]
	if hitConnection then
		hitConnection:Disconnect()
		hitConnections[part] = nil
	end
	hitsSeen[part] = nil
	if strikeBall == part then
		strikeBall = nil
	end
	if lastHitBall == part then
		lastHitBall = nil
	end
end

-- The nearest tracked ball within `extra` studs of its surface.
local function ballNear(at: Vector3, extra: number): BasePart?
	local list, points, biggest = {}, {}, 0
	for part in balls do
		table.insert(list, part)
		table.insert(points, part.Position)
		biggest = math.max(biggest, part.Size.Y / 2)
	end
	local i = BowlingView.nearest(points, at, biggest + extra)
	return if i then list[i] else nil
end

local function onReason()
	local h = hud
	if h and BowlingView.outCue(localPlayer:GetAttribute("RoundStatusReason")) == "LaneOut" then
		laneOutToken += 1
		local mine = laneOutToken
		pop(h.laneOut, 1)
		task.delay(FX.Wave.LaneOutSeconds, function()
			if laneOutToken == mine then
				h.laneOut.Visible = false
			end
		end)
	end
end

local function startSession()
	running = true
	lastWave = nil
	table.insert(sessionConnections, CollectionService:GetInstanceAddedSignal(TAG):Connect(onBallAdded))
	table.insert(sessionConnections, CollectionService:GetInstanceRemovedSignal(TAG):Connect(onBallRemoved))
	for _, part in CollectionService:GetTagged(TAG) do
		onBallAdded(part)
	end
	table.insert(sessionConnections, localPlayer:GetAttributeChangedSignal("RoundStatusReason"):Connect(onReason))
end

local function endSession()
	running = false
	lastWave = nil
	for _, c in sessionConnections do
		c:Disconnect()
	end
	table.clear(sessionConnections)
	for part in balls do
		onBallRemoved(part)
	end
	lastHitAt, lastHitBall, ownRagdollAt = nil, nil, nil
	stopShot()
	if hud then
		hud.gui.Enabled = false
		hud.banner.Visible = false
		hud.wavePop.Visible = false
		hud.double.Visible = false
		hud.laneOut.Visible = false
	end
end

-------------------------------------------------------------------------------
-- Wave counter and strike
-------------------------------------------------------------------------------
local stateFolder: Instance? = nil

local function onWave()
	local state = stateFolder :: Instance
	local wave = BowlingView.waveNumber(state:GetAttribute("BowlingWave"))
	if wave == nil then
		if running then
			endSession()
		end
		return
	end
	if not running then
		startSession()
	end
	local h = hud :: Hud
	h.gui.Enabled = true
	placeCounter()
	showPips(wave)
	if BowlingView.wavePop(lastWave, wave) then
		local info = BowlingRules.wave(Config.Bowling, wave)
		h.wavePopText.Text = `x{info.balls}`
		h.wavePopCurve.Visible = info.curves
		pop(h.wavePop, 1)
		pop(h.icon, 1)
		playSound("BowlingWave")
		local shown = wave
		task.delay(FX.Wave.PopSeconds, function()
			if lastWave == shown then
				h.wavePop.Visible = false
			end
		end)
	end
	lastWave = wave
end

local shownDots = -1
local function tickCountdown()
	local state = stateFolder
	if not running or not hud or not state then
		return
	end
	local h = hud :: Hud
	local startedAt = if state:GetAttribute("Phase") == "Playing"
		then BowlingView.roundStart(state:GetAttribute("PhaseEndsAt"), duration)
		else nil
	local cue = BowlingView.waveCue(
		Config.Bowling,
		startedAt,
		Workspace:GetServerTimeNow(),
		state:GetAttribute("BowlingWave"),
		FX.Wave.WarnSeconds,
		state:GetAttribute("BowlingNextWaveAt")
	)
	if cue.dots ~= shownDots then
		shownDots = cue.dots
		local beat = BowlingView.countdownBeat(cue.dots)
		for i, dot in h.dots do
			dot.Visible = i <= cue.dots
			if beat.color > 0 then
				dot.BackgroundColor3 = BEAT_COLORS[beat.color]
			end
		end
		if cue.dots > 0 then
			pop(h.icon, beat.pop)
			if cue.nextWave then
				pop(h.pips[cue.nextWave], beat.pop)
			end
		end
	end
	-- Curve markers point the way their ball will go as this camera sees it (at most MaxActiveBalls of them).
	local camera = Workspace.CurrentCamera
	if camera and next(markers) then
		local lane = laneInfo()
		local laneRight = if lane then lane.CFrame.RightVector else Vector3.xAxis
		for _, marker in markers do
			local side = BowlingView.curveScreenSign(marker.sign, laneRight, camera.CFrame.RightVector)
			marker.arrows.Rotation = if side < 0 then 180 else 0
		end
	end
end

local function onStrike(hitCount: any, position: any)
	-- Ignore anything outside a running round (a fire queued before this listener, or after the round stopped),
	-- a non-finite position (it would break the camera) and one far from the lane.
	if not running or not hud or typeof(position) ~= "Vector3" or not (position.Magnitude < math.huge) then
		return
	end
	local lane, roll, bounds = laneInfo()
	if not lane or not BowlingView.nearLane(position, lane.CFrame, lane.Size, FX.Ball.StrikeNearStuds) then
		return
	end
	local now = os.clock()
	local ball = ballNear(position, SHOT.TrackRadius)
	local count =
		math.max(BowlingView.ballHits(hitCount), if ball then BowlingView.ballHits(ball:GetAttribute("Hits")) else 0)
	local tier = BowlingView.strikeTier(FX, count)
	if not BowlingView.acceptStrike(shot, SHOT, now) then
		-- Too soon after the last one: only a bigger count reaches the banner, without a new pop.
		if now < bannerUntil and tier.pins > strikeCount then
			strikeCount = tier.pins
			drawBanner(tier)
		end
		return
	end
	strikeCount = tier.pins
	strikeBall = ball
	showStrike(tier)
	ImpactBurst.play(position, Vector3.yAxis, { palette = "win", scale = tier.burstScale, important = true })
	playSound("BowlingStrike")
	local mode: BowlingView.Mode = shotMode()
	if mode == "None" then
		return -- Reduce Motion: banner and burst only
	end
	kickAt = now
	kickFov = tier.kickFov
	if mode == "Full" then
		-- The overlay replaces the frame, so a shake would be hidden: the dolly and the FOV kick carry it.
		shotRoll = roll
		shotLane = bounds
		BowlingView.trigger(shot, SHOT, now, position)
	else
		CameraShake.shake(tier.shake, FX.Strike.ShakeSeconds, { position = position })
	end
	bindCamera()
end

local startConnections: { RBXScriptConnection } = {}
local diedConnection: RBXScriptConnection? = nil

function BowlingController.start()
	-- The contract asks for the listener at once: a fire with no listener is queued and delivered late (#63).
	table.insert(startConnections, Remotes.BowlingStrike.OnClientEvent:Connect(onStrike))
	table.insert(startConnections, localPlayer.CharacterRemoving:Connect(stopShot))
	local function watch(character: Model)
		watchOwnCharacter(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			if diedConnection then
				diedConnection:Disconnect()
			end
			diedConnection = humanoid.Died:Connect(stopShot)
		end
	end
	table.insert(startConnections, localPlayer.CharacterAdded:Connect(watch))
	if localPlayer.Character then
		task.spawn(watch, localPlayer.Character)
	end
	task.spawn(function()
		local built = buildHud()
		hud = built
		table.insert(startConnections, built.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCounter))
		local state = ReplicatedStorage:WaitForChild("RoundState")
		stateFolder = state
		table.insert(startConnections, state:GetAttributeChangedSignal("BowlingWave"):Connect(onWave))
		table.insert(startConnections, RunService.Heartbeat:Connect(tickCountdown))
		onWave() -- joining mid-round: the counter shows the current wave, without the wave pop
	end)
end

-- Restores the camera, drops every connection start() made and removes the HUD.
function BowlingController.stop()
	endSession()
	for _, c in startConnections do
		c:Disconnect()
	end
	table.clear(startConnections)
	if ragdollConnection then
		ragdollConnection:Disconnect()
		ragdollConnection = nil
	end
	if diedConnection then
		diedConnection:Disconnect()
		diedConnection = nil
	end
	if hud then
		hud.gui:Destroy()
		hud = nil
	end
	stateFolder = nil
end

return BowlingController
