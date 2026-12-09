--!strict
-- Ragdoll Bowling on the client (#68): the wave counter, ball feedback and the STRIKE moment.
-- Reads only what the server sets (#65): RoundState.BowlingWave (nil when the round isn't running) and
-- BowlingNextWaveAt, balls tagged BowlingBall (their Hits attribute), each character's Ragdolled attribute, the local
-- player's RoundStatusReason, and Remotes.BowlingStrike(hitCount, position). Sends nothing.
--   Wave counter: a googly ball icon and one pip per wave (icons first, "2/6" second); 3 s before a wave, dots
--     count down and the icon bounces; a new wave pops "ball x N" in the middle of the screen.
--   Knocked off the lane ("LaneOut"): "Off the lane!" under the ELIMINATED banner. Other reasons get nothing extra.
--   Balls: a violet trail on each tagged ball (they can stream in late or out early), and an ImpactBurst when a
--     character ragdolls next to one (the client's only sign of a hit).
--   Strike: a STRIKE banner with pins that pops with overshoot and grows with the ball's Hits, a burst at the ball, and a
--     client-only slow-motion camera: an overlay on the player's own camera (no CameraType switch), pushed in on the
--     striking ball, then blended back (rules in Shared.Bowling.BowlingView). The game never slows down.
-- Camera safety: the overlay is put on after every other camera step (Camera + 3) and taken off before any
--   (Camera - 3), so nothing reads it back. It stops at once when the round ends, the local character dies or
--   is removed, or stop() runs. A player still in danger keeps control (FOV kick only); Reduce Motion moves nothing.
-- Sounds: theme hooks BowlingRoll, BowlingHit, BowlingStrike, BowlingWave (GooglyBall theme sfxIds, owed).
-- Spec (pure parts): tests/unit/shared/Bowling/BowlingView.spec.luau

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local BowlingFxConfig = require(ReplicatedStorage.Shared.Bowling.BowlingFxConfig)
local BowlingRules = require(ReplicatedStorage.Shared.Rounds.Bowling.BowlingRules)
local BowlingView = require(ReplicatedStorage.Shared.Bowling.BowlingView)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RoundDefinitions = require(ReplicatedStorage.Shared.Round.RoundDefinitions)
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

local localPlayer = Players.LocalPlayer
local theme = nil :: { sfxIds: { [string]: number }? }?
local duration = Config.Round.RoundSeconds
for _, def in RoundDefinitions do
	if def.id == "Bowling" then
		theme = def.theme
		duration = def.durationSeconds or duration
	end
end

-- Plays a theme sound if the theme has one (none yet: the ids are owed by a person). Returns the Sound.
local function playSound(key: string, parent: Instance?, looped: boolean?): Sound?
	local ids = theme and theme.sfxIds
	local id = ids and ids[key]
	if not id then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = `rbxassetid://{id}`
	sound.Looped = looped == true
	sound.Parent = parent or SoundService
	sound:Play()
	if not sound.Looped then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	return sound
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

-- Every popping piece gets its UIScale when it's built.
local function scaleOf(object: GuiObject): UIScale
	return object:FindFirstChildOfClass("UIScale") :: UIScale -- lihfolk-ignore: findfirstchild-chain (built with one)
end

local function pop(object: GuiObject, scale: number)
	local uiScale = scaleOf(object)
	uiScale.Scale = scale * 0.3
	object.Visible = true
	TweenService:Create(uiScale, BACK_OUT, { Scale = scale }):Play()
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
	banner: Frame,
	bannerText: TextLabel,
	pins: Frame,
	laneOut: TextLabel,
}

local function buildHud(): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "BowlingHud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- same as RoundHud, so the counter lines up under its pill
	gui.DisplayOrder = 6
	gui.Enabled = false

	local pip = FX.Wave.PipSize
	local counter = Instance.new("Frame")
	counter.Name = "WaveCounter"
	counter.AnchorPoint = Vector2.new(0.5, 0)
	counter.Size = UDim2.fromOffset(pip * 2 + Config.Bowling.WaveCount * (pip + 6) + 56, pip * 2 + 16)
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
		local dot = circle(`Dot{i}`, counter, UDim2.fromOffset(10, 10), FX.Colors.Strike)
		dot.Position = UDim2.new(0.5, (i - (FX.Wave.WarnSeconds + 1) / 2) * 16, 0, pip * 2 + 9)
		outline(dot, 1.5)
		dot.Visible = false
		table.insert(dots, dot)
	end

	-- New wave: a big ball icon and "x N" (how many balls this wave) in the middle, wordless.
	local wavePop = Instance.new("Frame")
	wavePop.Name = "WavePop"
	wavePop.AnchorPoint = Vector2.new(0.5, 0.5)
	wavePop.Position = UDim2.fromScale(0.5, 0.36)
	wavePop.Size = UDim2.fromOffset(200, 90)
	wavePop.BackgroundTransparency = 1
	wavePop.Visible = false
	Instance.new("UIScale").Parent = wavePop
	ballIcon("Icon", wavePop, 80).Position = UDim2.fromScale(0.25, 0.5)
	local wavePopText = UiKit.label("Count", wavePop, 64)
	wavePopText.AnchorPoint = Vector2.new(0, 0.5)
	wavePopText.Position = UDim2.fromScale(0.5, 0.5)
	wavePopText.Size = UDim2.fromScale(0.5, 0.8)
	wavePop.Parent = gui

	-- STRIKE banner with a row of pins (one per player hit) under it.
	local banner = Instance.new("Frame")
	banner.Name = "Strike"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.3)
	banner.Size = UDim2.fromScale(0.6, 0.22)
	banner.BackgroundTransparency = 1
	banner.Visible = false
	Instance.new("UIScale").Parent = banner
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(640, 200)
	size.Parent = banner
	local bannerText = UiKit.label("Text", banner, 110)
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

	-- Knocked off the lane: a short line under the ELIMINATED banner (SpectateController, at 0.4).
	local laneOut = UiKit.label("LaneOut", gui, 48)
	laneOut.AnchorPoint = Vector2.new(0.5, 0.5)
	laneOut.Position = UDim2.fromScale(0.5, 0.53)
	laneOut.Size = UDim2.fromScale(0.6, 0.08)
	laneOut.TextColor3 = UiKit.Colors.Danger
	laneOut.Text = "Off the lane!"
	laneOut.Visible = false
	Instance.new("UIScale").Parent = laneOut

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
		banner = banner,
		bannerText = bannerText,
		pins = pins,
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
local function showStrike(tier: BowlingView.Tier)
	local h = hud :: Hud
	bannerToken += 1
	bannerUntil = os.clock() + FX.Strike.BannerSeconds
	local mine = bannerToken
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
		pin.Size = UDim2.new(0, 18, 1, 0)
		pin.BackgroundColor3 = FX.Colors.Pin
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = pin
		outline(pin, 2)
		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.fromScale(1, 0.12)
		stripe.Position = UDim2.fromScale(0, 0.28)
		stripe.BorderSizePixel = 0
		stripe.BackgroundColor3 = FX.Colors.PinStripe
		stripe.Parent = pin
		pin.LayoutOrder = i
		pin.Parent = h.pins
	end
	h.banner.Rotation = if tier.pins % 2 == 0 then -4 else 4
	pop(h.banner, tier.scale)
	task.delay(FX.Strike.BannerSeconds, function()
		if bannerToken == mine then
			local shrink = TweenService:Create(scaleOf(h.banner), QUICK, { Scale = 0 })
			shrink.Completed:Once(function()
				if bannerToken == mine then
					h.banner.Visible = false
				end
			end)
			shrink:Play()
		end
	end)
end

-------------------------------------------------------------------------------
-- Strike camera (overlay; see header)
-------------------------------------------------------------------------------
local shot = BowlingView.newShot()
local kickAt: number? = nil
local kickFov = 0
local strikeBall: BasePart? = nil
local strikePosition = Vector3.zero
local strikeRoll = Vector3.zAxis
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
	return not BowlingView.active(shot, now) and not (kickAt ~= nil and now - kickAt < FX.Strike.KickSeconds)
end

local function applyCamera()
	local camera = Workspace.CurrentCamera
	local now = os.clock()
	local mode: BowlingView.Mode = shotMode()
	if mode ~= "Full" then
		BowlingView.release(shot, SHOT, now)
	end
	local w = BowlingView.weight(shot, SHOT, now)
	local fov = BowlingView.fovOffset(shot, SHOT, now, mode, kickFov, kickAt, FX.Strike.KickSeconds)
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
		local ball = strikeBall
		if ball and ball.Parent then
			strikePosition = ball.Position
			local v = ball.AssemblyLinearVelocity
			if Vector3.new(v.X, 0, v.Z).Magnitude > 1 then
				strikeRoll = v
			end
		end
		local span = shot.releaseAt + shot.outSeconds - shot.firstAt
		local progress = math.clamp((now - shot.firstAt) / math.max(span, 1e-3), 0, 1)
		camera.CFrame = savedCFrame:Lerp(BowlingView.shotFrame(strikePosition, strikeRoll, progress, SHOT), w)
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
local hitConnections: { [BasePart]: RBXScriptConnection } = {}
local strikeConnection: RBXScriptConnection? = nil
local sessionConnections: { RBXScriptConnection } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}
local running = false
local lastWave: number? = nil
local laneOutToken = 0

-- The lane's frame: balls roll along its LookVector (the builder points it at the player end), its
-- RightVector is the balls' axle.
local function laneFrame(): CFrame
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = arenas and arenas:FindFirstChild("Bowling")
	local lane = arena and arena:FindFirstChild("Lane")
	return if lane and lane:IsA("BasePart") then lane.CFrame else CFrame.identity
end

local function onBallAdded(instance: Instance)
	if not running or not instance:IsA("BasePart") or balls[instance] or not instance:IsDescendantOf(Workspace) then
		return
	end
	local part = instance :: BasePart
	-- The trail hangs on the ball's axle, which keeps still while it spins, so the trail doesn't corkscrew.
	local axle = part.CFrame:VectorToObjectSpace(laneFrame().RightVector) * (part.Size.Y * 0.35)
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
	local made: { Instance } = { a0, a1, trail }
	local roll = playSound("BowlingRoll", part, true)
	if roll then
		table.insert(made, roll)
	end
	balls[part] = made
	ballCount += 1
	-- The server's Hits keeps climbing after the strike fires: the banner grows with it while it's up.
	hitConnections[part] = part:GetAttributeChangedSignal("Hits"):Connect(function()
		local n = BowlingView.ballHits(part:GetAttribute("Hits"))
		if part == strikeBall and os.clock() < bannerUntil and n > strikeCount then
			strikeCount = n
			showStrike(BowlingView.strikeTier(FX, n))
		end
	end)
end

local function onBallRemoved(instance: Instance)
	local made = balls[instance :: BasePart]
	if made then
		for _, thing in made do
			thing:Destroy()
		end
		balls[instance :: BasePart] = nil
		ballCount -= 1
	end
	local hitConnection = hitConnections[instance :: BasePart]
	if hitConnection then
		hitConnection:Disconnect()
		hitConnections[instance :: BasePart] = nil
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

-- A character ragdolled next to a ball: the client's only sign that the ball hit it.
local function onRagdolled(player: Player, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local ball = ballNear(root.Position, FX.Ball.HitMargin)
	if not ball then
		return
	end
	local away = root.Position - ball.Position
	local normal = if away.Magnitude > 1e-3 then away.Unit else Vector3.yAxis
	ImpactBurst.play(ball.Position + normal * ball.Size.Y / 2, normal, {
		palette = "shove",
		scale = FX.Ball.ImpactScale,
		important = player == localPlayer,
	})
	playSound("BowlingHit", ball)
end

local function watchCharacter(player: Player, character: Model)
	local old = characterConnections[player]
	if old then
		old:Disconnect()
	end
	characterConnections[player] = character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		if character:GetAttribute("Ragdolled") == true then
			onRagdolled(player, character)
		end
	end)
end

local function watchPlayer(player: Player)
	table.insert(
		sessionConnections,
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
	)
	if player.Character then
		watchCharacter(player, player.Character)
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
	table.insert(sessionConnections, Players.PlayerAdded:Connect(watchPlayer))
	table.insert(
		sessionConnections,
		Players.PlayerRemoving:Connect(function(player)
			local c = characterConnections[player]
			if c then
				c:Disconnect()
				characterConnections[player] = nil
			end
		end)
	)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	table.insert(
		sessionConnections,
		localPlayer:GetAttributeChangedSignal("RoundStatusReason"):Connect(function()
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
		end)
	)
end

local function endSession()
	running = false
	lastWave = nil
	for _, c in sessionConnections do
		c:Disconnect()
	end
	table.clear(sessionConnections)
	for _, c in characterConnections do
		c:Disconnect()
	end
	table.clear(characterConnections)
	for part in balls do
		onBallRemoved(part)
	end
	stopShot()
	if hud then
		hud.gui.Enabled = false
		hud.banner.Visible = false
		hud.wavePop.Visible = false
		hud.laneOut.Visible = false
	end
end

-------------------------------------------------------------------------------
-- Wave counter and strike
-------------------------------------------------------------------------------
local stateFolder: Instance? = nil

-- Round start (wave 0, not a mid-round join): once the server has moved the player to their pin spot, turn their
-- camera to look up the lane at the ball end, so the first ball comes into view. One cut, before any ball, and only
-- for a player who is in the round, on their feet, on the default camera.
local function faceLaneSoon()
	task.delay(FX.Wave.FaceDelaySeconds, function()
		local state = stateFolder
		local camera = Workspace.CurrentCamera
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			not running
			or not state
			or state:GetAttribute("BowlingWave") ~= 0
			or not camera
			or camera.CameraType ~= Enum.CameraType.Custom
			or not root
			or not root:IsA("BasePart")
			or localPlayer:GetAttribute("RoundStatus") ~= "Alive"
			or (character :: Model):GetAttribute("Ragdolled") == true
		then
			return
		end
		camera.CFrame =
			BowlingView.laneFacing(root.Position, laneFrame().LookVector, FX.Wave.FaceDistance, FX.Wave.FaceHeight)
	end)
end

local function onWave()
	local state = stateFolder :: Instance
	local wave = state:GetAttribute("BowlingWave")
	if typeof(wave) ~= "number" then
		if running then
			endSession()
		end
		return
	end
	if not running then
		startSession()
		if wave == 0 then
			faceLaneSoon()
		end
	end
	local h = hud :: Hud
	h.gui.Enabled = true
	placeCounter()
	showPips(wave)
	if BowlingView.wavePop(lastWave, wave) then
		h.wavePopText.Text = `x{BowlingRules.wave(Config.Bowling, wave).balls}`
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
		for i, dot in h.dots do
			dot.Visible = i <= cue.dots
		end
		if cue.dots > 0 then
			pop(h.icon, 1.35)
			if cue.nextWave then
				pop(h.pips[cue.nextWave], 1.3)
			end
		end
	end
end

local function onStrike(hitCount: any, position: any)
	-- Ignore anything outside a running round (a fire queued before this listener, or after the round stopped).
	-- A NaN or infinite position would break the camera's CFrame.
	if not running or typeof(position) ~= "Vector3" or not (position.Magnitude < math.huge) or not hud then
		return
	end
	local now = os.clock()
	local ball = ballNear(position, SHOT.TrackRadius)
	local count =
		math.max(BowlingView.ballHits(hitCount), if ball then BowlingView.ballHits(ball:GetAttribute("Hits")) else 0)
	local tier = BowlingView.strikeTier(FX, count)
	strikeCount = tier.pins
	strikeBall = ball
	strikePosition = position
	strikeRoll = laneFrame().LookVector
	showStrike(tier)
	ImpactBurst.play(position, Vector3.yAxis, { palette = "win", scale = tier.burstScale, important = true })
	playSound("BowlingStrike")
	local mode: BowlingView.Mode = shotMode()
	if mode == "None" then
		return -- Reduce Motion: banner and burst only
	end
	CameraShake.shake(tier.shake, FX.Strike.ShakeSeconds, { position = position })
	kickAt = now
	kickFov = tier.kickFov
	if mode == "Full" then
		BowlingView.trigger(shot, SHOT, now)
	end
	bindCamera()
end

function BowlingController.start()
	-- The contract asks for the listener at once: a fire with no listener is queued and delivered late (#63).
	strikeConnection = Remotes.BowlingStrike.OnClientEvent:Connect(onStrike)
	local function forget()
		stopShot()
	end
	localPlayer.CharacterRemoving:Connect(forget)
	local function watchDeath(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(forget)
		end
	end
	localPlayer.CharacterAdded:Connect(watchDeath)
	if localPlayer.Character then
		task.spawn(watchDeath, localPlayer.Character)
	end
	task.spawn(function()
		hud = buildHud()
		local h = hud :: Hud
		h.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCounter)
		local state = ReplicatedStorage:WaitForChild("RoundState")
		stateFolder = state
		state:GetAttributeChangedSignal("BowlingWave"):Connect(onWave)
		RunService.Heartbeat:Connect(tickCountdown)
		onWave() -- joining mid-round: the counter shows the current wave, without the wave pop
	end)
end

-- Restores the camera and drops the round's listeners (also what a round end does).
function BowlingController.stop()
	endSession()
	if strikeConnection then
		strikeConnection:Disconnect()
		strikeConnection = nil
	end
end

return BowlingController
