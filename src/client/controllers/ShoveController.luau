--!strict
-- The shove on the client (#41): input, the mobile button, the charge meter, the swing and the hit effects.
-- Tap, click or press for a quick shove; hold to charge up to Config.Shove.MaxCharge and release to fire.
-- Keyboard F or left click, gamepad R2 or X, and a big touch button just left of the jump button.
-- The client only sends Remotes.Shove(chargeSeconds). The server picks the target and fires ShoveFx to every
-- client, which plays the impact (white flash, burst, "BONK!" word, shake and sound).
-- The button hides and input is ignored outside Playing, while out of the round, ragdolled or dead.
-- Timing rules: src/shared/Shove/ShoveCharge.luau. Contract: src/shared/Remotes.luau.

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShoveCharge = require(ReplicatedStorage.Shared.Shove.ShoveCharge)
local ShoveSound = require(ReplicatedStorage.Shared.Audio.ShoveSound)
local Sfx = require(script.Parent.Parent.sfx.Sfx)

-- Group-owned asset (Risotto Games). 0 means not uploaded yet: the swing still plays without it.
-- The hit and whiff sounds are SoundManifest's ShoveHit and ShoveWhiff, played through the SFX kit.
local SWING_ANIMATION_ID = 84912390786283 -- "Shove Swing", hand-keyed, 0.52 s

local ACTION = "Shove"
local SHOVE_WHITE = Color3.fromRGB(255, 255, 255) -- the shove's signature colour (vault: Signature Colour Language)
local FULL_YELLOW = Color3.fromRGB(255, 220, 90) -- HUD yellow, for a full charge
local INK = Color3.fromRGB(20, 20, 30)
local FONT = Font.fromEnum(Enum.Font.FredokaOne)
local SWING_SECONDS = 0.18
local WORD_SECONDS = 0.6
local SHAKE_BIND = "ShoveShake"

local ShoveController = {}

local localPlayer = Players.LocalPlayer
local charge = ShoveCharge.new()
local roundState: Instance? = nil
local usable = false
local touchInput: InputObject? = nil
local meterConnection: RBXScriptConnection? = nil
local swingTrack: AnimationTrack? = nil

local gui: ScreenGui
local button: TextButton
local buttonScale: UIScale
local cooldownShade: Frame
local meter: BillboardGui
local meterFill: Frame

-- Effects are cut back at low graphics settings and on phones left on Automatic (vault: VFX Budget for
-- Mobile), but never removed. The rule is ShoveCharge.effectsScale.
local function effectsScale(): number
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	return ShoveCharge.effectsScale(if ok then level else nil, touch)
end

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function humanoidOf(character: Model?): Humanoid?
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- Through the SFX kit's SFX bus, pooled and under the voice cap. `own`: it happened to the local player's
-- own character, so it plays 2D (the camera is the listener, often 15 to 25 studs behind you). Everything
-- else plays at `root`. `mine`: the local player shoved or was hit, so it isn't quieted as an onlooker's.
local function playSound(name: string, root: BasePart?, own: boolean, mine: boolean, strength: number)
	if not own and root == nil then
		return
	end
	Sfx.play(name, if own then nil else root, ShoveSound.options(strength, mine))
end

-- A short white arc swept in front of `character`. Played for the shover at once, and for everyone else
-- when ShoveFx arrives, so a whiff still reads.
local function swing(character: Model, strength: number)
	local root = rootOf(character)
	if not root then
		return
	end
	local left = Instance.new("Attachment")
	left.Position = Vector3.new(-2.2, 0.6, -1.2)
	local right = Instance.new("Attachment")
	right.Position = Vector3.new(2.2, 0.6, -1.2)
	local beam = Instance.new("Beam")
	beam.Attachment0 = left
	beam.Attachment1 = right
	beam.CurveSize0 = -2.4
	beam.CurveSize1 = 2.4
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.Color = ColorSequence.new(SHOVE_WHITE)
	beam.Width0 = 0.4 + 0.8 * strength
	beam.Width1 = 0.4 + 0.8 * strength
	beam.Segments = 12
	left.Parent = root
	right.Parent = root
	beam.Parent = root
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - started) / SWING_SECONDS
		if t >= 1 or not beam.Parent then
			connection:Disconnect()
			beam:Destroy()
			left:Destroy()
			right:Destroy()
			return
		end
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(math.clamp(t * 0.9, 0.01, 0.98), 0.1 + 0.9 * t),
			NumberSequenceKeypoint.new(1, 1),
		})
	end)
	if character == localPlayer.Character and swingTrack then
		swingTrack:Play(0.05)
	end
end

local function flash(target: Model, strength: number)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = SHOVE_WHITE
	highlight.OutlineColor = SHOVE_WHITE
	highlight.FillTransparency = 0.2
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = target
	TweenService:Create(highlight, TweenInfo.new(0.12 + 0.1 * strength), {
		FillTransparency = 1,
		OutlineTransparency = 1,
	}):Play()
	Debris:AddItem(highlight, 0.3)
end

local function burst(root: BasePart, strength: number)
	local attachment = Instance.new("Attachment")
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(SHOVE_WHITE)
	emitter.LightEmission = 0.8
	emitter.Lifetime = NumberRange.new(0.25, 0.45)
	emitter.Speed = NumberRange.new(12, 22 + 18 * strength)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 6
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6 + 0.6 * strength),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Parent = attachment
	attachment.Parent = root
	emitter:Emit(math.max(4, math.floor((8 + 12 * strength) * effectsScale())))
	Debris:AddItem(attachment, 0.6)
end

-- A big word over the target, so the hit reads with the sound off (persona Zoey).
local function word(target: Model, strength: number)
	local head = target:FindFirstChild("Head")
	local adornee = if head and head:IsA("BasePart") then head else rootOf(target)
	if not adornee then
		return
	end
	local full = strength >= 1
	local board = Instance.new("BillboardGui")
	board.Adornee = adornee
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Size = UDim2.fromScale(5 + 3 * strength, 2 + 1.2 * strength)
	board.StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0)
	board.MaxDistance = 250
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = FONT
	label.Text = if full then "BONK!!" else "BONK!"
	label.TextScaled = true
	label.TextColor3 = if full then FULL_YELLOW else SHOVE_WHITE
	label.Rotation = math.random(-12, 12)
	label.Parent = board
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = INK
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = label
	board.Parent = adornee
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	TweenService:Create(
		board,
		TweenInfo.new(WORD_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0) }
	):Play()
	TweenService:Create(label, TweenInfo.new(0.2, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.4), {
		TextTransparency = 1,
	}):Play()
	TweenService:Create(stroke, TweenInfo.new(0.2, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.4), {
		Transparency = 1,
	}):Play()
	Debris:AddItem(board, WORD_SECONDS + 0.05)
end

-- A short camera shake for the shover and the target. It nudges the camera's position (not its angle) right
-- after the camera scripts run (Camera + 1), so it also works while ragdolled, when the camera follows the
-- head and Humanoid.CameraOffset does nothing. The default camera rebuilds its position every frame from its
-- own focus and angle, so the nudge never builds up. One shake at a time (ShoveCharge.addShake).
local shakeState: ShoveCharge.Shake? = nil
local shakeBound = false

local function shakeStep()
	local amplitude = ShoveCharge.shakeAt(shakeState, os.clock())
	if amplitude <= 0 then
		shakeState = nil
		shakeBound = false
		RunService:UnbindFromRenderStep(SHAKE_BIND)
		return
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CFrame *= CFrame.new((math.random() - 0.5) * amplitude, (math.random() - 0.5) * amplitude, 0)
	end
end

local function shake(strength: number)
	local amplitude = (0.15 + 0.45 * strength) * effectsScale()
	shakeState = ShoveCharge.addShake(shakeState, amplitude, os.clock())
	if not shakeBound then
		shakeBound = true
		RunService:BindToRenderStep(SHAKE_BIND, Enum.RenderPriority.Camera.Value + 1, shakeStep)
	end
end

-- Remotes.ShoveFx: (shoverUserId, target: Model?, charge). Arguments come from the server but are checked
-- anyway, so a bad value can only skip an effect.
local function onShoveFx(shoverUserId: unknown, target: unknown, serverCharge: unknown)
	local strength = ShoveCharge.strength(serverCharge)
	local shover = if typeof(shoverUserId) == "number" then Players:GetPlayerByUserId(shoverUserId) else nil
	local shoverCharacter = shover and shover.Character
	if shover ~= localPlayer and shoverCharacter then
		swing(shoverCharacter, strength)
	end
	if typeof(target) ~= "Instance" or not target:IsA("Model") or not target:IsDescendantOf(Workspace) then
		if shoverCharacter then
			local mine = shover == localPlayer
			playSound(ShoveSound.WHIFF, rootOf(shoverCharacter), mine, mine, strength)
		end
		return
	end
	local targetRoot = rootOf(target)
	local onMe = target == localPlayer.Character
	local mine = shover == localPlayer or onMe
	flash(target, strength)
	word(target, strength)
	if targetRoot then
		burst(targetRoot, strength)
	end
	playSound(ShoveSound.HIT, targetRoot, onMe, mine, strength)
	if mine then
		shake(strength)
	end
end

local function showMeter(fill: number, cooldown: number)
	local character = localPlayer.Character
	local head = character and character:FindFirstChild("Head")
	meter.Adornee = if head and head:IsA("BasePart") then head else nil
	meter.Enabled = fill > 0
	meterFill.Size = UDim2.fromScale(fill, 1)
	meterFill.BackgroundColor3 = if fill >= 1 then FULL_YELLOW else SHOVE_WHITE
	buttonScale.Scale = 1 + 0.12 * fill
	cooldownShade.Size = UDim2.fromScale(1, cooldown)
end

local function stopMeter()
	if meterConnection then
		meterConnection:Disconnect()
		meterConnection = nil
	end
	showMeter(0, 0)
end

-- Runs only while charging or cooling down.
local function startMeter()
	if meterConnection then
		return
	end
	meterConnection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local fill = ShoveCharge.fill(charge, now)
		local cooldown = ShoveCharge.cooldownLeft(charge, now)
		if fill == 0 and cooldown == 0 and not ShoveCharge.isCharging(charge) then
			stopMeter()
			return
		end
		showMeter(fill, cooldown)
	end)
end

local function press()
	if not usable then
		return
	end
	ShoveCharge.press(charge, os.clock())
	startMeter()
end

local function release()
	local chargeSeconds = ShoveCharge.release(charge, os.clock())
	if chargeSeconds == nil then
		return
	end
	Remotes.Shove:FireServer(chargeSeconds)
	local character = localPlayer.Character
	if character then
		-- Swing at once for feel; the hit itself waits for the server's ShoveFx.
		swing(character, ShoveCharge.strength(chargeSeconds))
	end
	startMeter()
end

local function onAction(_: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	if not usable then
		return Enum.ContextActionResult.Pass
	end
	if inputState == Enum.UserInputState.Begin then
		press()
	elseif inputState == Enum.UserInputState.End then
		release()
	elseif inputState == Enum.UserInputState.Cancel then
		ShoveCharge.cancel(charge)
	end
	return Enum.ContextActionResult.Pass
end

-- Places the touch button just left of and above Roblox's jump button, so it never covers the jump button
-- or the thumbstick. Follows the jump button when the screen rotates or resizes.
local function findJumpButton(): GuiObject?
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	if not touchGui or not touchGui:IsA("ScreenGui") then
		return nil
	end
	-- Use the same screen space as the touch controls, so AbsolutePosition values line up.
	gui.IgnoreGuiInset = touchGui.IgnoreGuiInset
	gui.ScreenInsets = touchGui.ScreenInsets
	local found = touchGui:FindFirstChild("JumpButton", true)
	return if found and found:IsA("GuiObject") then found else nil
end

local watchedJump: GuiObject? = nil
local jumpConnections: { RBXScriptConnection } = {}

local function placeButton()
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local jump = findJumpButton()
	-- Roblox rebuilds and re-lays out its touch controls on rotation and device changes, sometimes after the
	-- viewport has already changed, so follow the jump button itself.
	if jump ~= watchedJump then
		for _, connection in jumpConnections do
			connection:Disconnect()
		end
		table.clear(jumpConnections)
		watchedJump = jump
		if jump then
			table.insert(jumpConnections, jump:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeButton))
			table.insert(jumpConnections, jump:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeButton))
		end
	end
	local jumpSize: number
	local jumpCorner: Vector2
	if jump and jump.AbsoluteSize.X > 0 then
		jumpSize = jump.AbsoluteSize.X
		jumpCorner = jump.AbsolutePosition
	else
		-- Roblox's own jump button layout, as a fallback until it exists.
		local small = math.min(viewport.X, viewport.Y) <= 500
		jumpSize = if small then 70 else 120
		jumpCorner = if small then viewport - Vector2.new(95, 90) else viewport - Vector2.new(170, 210)
	end
	local size = math.floor(jumpSize * 1.15)
	local gap = math.max(10, jumpSize * 0.15)
	button.Size = UDim2.fromOffset(size, size)
	button.Position = UDim2.fromOffset(jumpCorner.X - gap - size, jumpCorner.Y - size * 0.45)
end

local function refresh()
	local character = localPlayer.Character
	local humanoid = humanoidOf(character)
	local state = roundState
	usable = ShoveCharge.canShove(
		state and state:GetAttribute("Phase"),
		localPlayer:GetAttribute("RoundStatus"),
		character ~= nil and character:GetAttribute("Ragdolled") == true,
		humanoid ~= nil and humanoid.Health > 0
	)
	if not usable then
		-- Ragdolled or knocked out mid-hold: drop the charge, send nothing.
		ShoveCharge.cancel(charge)
		touchInput = nil
		stopMeter()
	end
	button.Visible = usable and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if button.Visible then
		-- Deferred so Roblox's touch controls lay out first after a rotation or resize.
		task.defer(placeButton)
	end
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Shove"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	button = Instance.new("TextButton")
	button.Name = "ShoveButton"
	button.AutoButtonColor = false
	button.BackgroundColor3 = SHOVE_WHITE
	button.BackgroundTransparency = 0.1
	button.FontFace = FONT
	button.Text = "✋"
	button.TextScaled = true
	button.TextColor3 = INK
	button.Visible = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = 4
	stroke.Color = INK
	stroke.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.18, 0)
	padding.PaddingBottom = UDim.new(0.18, 0)
	padding.Parent = button
	buttonScale = Instance.new("UIScale")
	buttonScale.Parent = button

	-- Grey shade that drains from the top while the cooldown runs, so spam taps can see why nothing happens.
	cooldownShade = Instance.new("Frame")
	cooldownShade.Name = "Cooldown"
	cooldownShade.AnchorPoint = Vector2.new(0.5, 1)
	cooldownShade.Position = UDim2.fromScale(0.5, 1)
	cooldownShade.Size = UDim2.fromScale(1, 0)
	cooldownShade.BackgroundColor3 = INK
	cooldownShade.BackgroundTransparency = 0.45
	cooldownShade.BorderSizePixel = 0
	cooldownShade.Parent = button
	local shadeCorner = Instance.new("UICorner")
	shadeCorner.CornerRadius = UDim.new(0.5, 0)
	shadeCorner.Parent = cooldownShade

	button.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			-- The newest press wins, so an end that never arrived can't leave the button stuck.
			touchInput = input
			press()
		end
	end)

	-- Charge meter over the player's own head: seen on every device, and in clips. Parented to PlayerGui
	-- itself: a BillboardGui inside a ScreenGui doesn't render.
	meter = Instance.new("BillboardGui")
	meter.Name = "ShoveMeter"
	meter.AlwaysOnTop = true
	meter.Enabled = false
	meter.LightInfluence = 0
	meter.ResetOnSpawn = false
	meter.Size = UDim2.fromScale(3.2, 0.45)
	meter.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = INK
	back.BackgroundTransparency = 0.3
	back.Parent = meter
	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(0.5, 0)
	backCorner.Parent = back
	meterFill = Instance.new("Frame")
	meterFill.Size = UDim2.fromScale(0, 1)
	meterFill.BackgroundColor3 = SHOVE_WHITE
	meterFill.BorderSizePixel = 0
	meterFill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = meterFill

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	gui.Parent = playerGui
	meter.Parent = playerGui
end

local function loadSwing(character: Model)
	swingTrack = nil
	if SWING_ANIMATION_ID == 0 then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	local animator = humanoid and humanoid:WaitForChild("Animator", 10)
	if not animator or not animator:IsA("Animator") then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = `rbxassetid://{SWING_ANIMATION_ID}`
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	swingTrack = track
end

local function watchCharacter(character: Model)
	charge = ShoveCharge.new()
	character:GetAttributeChangedSignal("Ragdolled"):Connect(refresh)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.HealthChanged:Connect(refresh)
		end
		loadSwing(character)
		refresh()
	end)
end

function ShoveController.start()
	task.spawn(function()
		build()
		ContextActionService:BindAction(
			ACTION,
			onAction,
			false,
			Enum.KeyCode.F,
			Enum.UserInputType.MouseButton1,
			Enum.KeyCode.ButtonR2,
			Enum.KeyCode.ButtonX
		)
		-- The finger (or mouse, in the device emulator) can end off the button, so listen everywhere. A touch
		-- keeps its InputObject from start to end; a mouse press can end on a different object of the same type.
		UserInputService.InputEnded:Connect(function(input: InputObject)
			local held = touchInput
			if held == nil then
				return
			end
			local kind = input.UserInputType
			if input == held or (kind == held.UserInputType and kind ~= Enum.UserInputType.Touch) then
				touchInput = nil
				release()
			end
		end)
		Sfx.setupBuses()
		Sfx.preload({ ShoveSound.HIT, ShoveSound.WHIFF })
		Remotes.ShoveFx.OnClientEvent:Connect(onShoveFx)

		local state = ReplicatedStorage:WaitForChild("RoundState")
		roundState = state
		state:GetAttributeChangedSignal("Phase"):Connect(refresh)
		localPlayer:GetAttributeChangedSignal("RoundStatus"):Connect(refresh)
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
		local camera = Workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
		end
		-- The touch controls (and their jump button) can be created after this controller starts.
		localPlayer:WaitForChild("PlayerGui").DescendantAdded:Connect(function(added: Instance)
			if added.Name == "JumpButton" then
				task.defer(refresh)
			end
		end)
		localPlayer.CharacterAdded:Connect(watchCharacter)
		if localPlayer.Character then
			watchCharacter(localPlayer.Character)
		end
		refresh()
	end)
end

return ShoveController
