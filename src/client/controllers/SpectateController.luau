--!strict
-- Spectate camera and eliminated UI (#43).
-- Reads the server's elimination state (EliminationService), no remotes:
--   Player.RoundStatus ("Alive" | "Eliminated" | nil) on every player, RoundState.Phase and RoundState.AliveCount.
-- Once the local player is out: a short ELIMINATED banner, then a spectate camera that starts on an
-- overview of the round and cycles through alive players (Q/E, gamepad L1/R1, big on-screen buttons).
-- A late joiner during Playing gets the same camera without the banner. The normal camera comes back when
-- the round ends (RoundStatus clears). Rules: src/shared/Spectate/SpectateRules.luau.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SpectateRules = require(ReplicatedStorage.Shared.Spectate.SpectateRules)

type Target = Player | "Overview"

local BANNER_SECONDS = 2 -- the banner shows this long before the camera leaves the player
local OVERVIEW_SMOOTHING = 4 -- higher follows the players faster
local RENDER_STEP = "Spectate"
local ACTION_NEXT = "SpectateNext"
local ACTION_PREVIOUS = "SpectatePrevious"
local DANGER = Color3.fromRGB(255, 85, 50) -- knockout red-orange (vault: Signature Colour Language)
local INK = Color3.fromRGB(20, 20, 30)

local SpectateController = {}

local localPlayer = Players.LocalPlayer
local mode: SpectateRules.Mode = "Off" :: SpectateRules.Mode
local target: Target? = nil
local cameraActive = false
local state: Instance -- ReplicatedStorage.RoundState, set in start
local modeToken = 0 -- bumped on every mode change, so a pending banner timer from an old mode does nothing

local gui: ScreenGui
local banner: TextLabel
local bannerScale: UIScale
local bar: Frame
local watchingLabel: TextLabel
local countLabel: TextLabel
local hintLabel: TextLabel

local function text(name: string, parent: Instance, maxSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Text = ""
	label.Parent = parent
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize
	limit.MinTextSize = 14
	limit.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = INK
	stroke.Parent = label
	return label
end

local function rounded(object: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(radius, 0)
	corner.Parent = object
end

local function arrowButton(name: string, glyph: string, x: number, onPress: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(x, 0.5)
	button.Position = UDim2.fromScale(x, 0.5)
	button.Size = UDim2.fromScale(1, 0.86)
	button.BackgroundColor3 = Color3.fromRGB(255, 220, 90)
	button.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	button.Text = glyph
	button.TextColor3 = INK
	button.TextScaled = true
	button.Parent = bar
	local square = Instance.new("UIAspectRatioConstraint")
	square.AspectRatio = 1
	square.Parent = button
	rounded(button, 0.3)
	button.Activated:Connect(onPress)
	return button
end

local cycle: (step: number) -> () -- defined below, needed by the buttons

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Spectate"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	banner = text("Banner", gui, 96)
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.4)
	banner.Size = UDim2.fromScale(0.8, 0.18)
	banner.TextColor3 = DANGER
	banner.Text = "ELIMINATED!"
	banner.Visible = false
	bannerScale = Instance.new("UIScale")
	bannerScale.Parent = banner

	-- Bottom centre, between the thumbstick and the jump button, clear of the round HUD pill at the top.
	bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -12)
	bar.Size = UDim2.fromScale(0.46, 0.15)
	bar.BackgroundColor3 = Color3.fromRGB(25, 25, 40)
	bar.BackgroundTransparency = 0.25
	bar.Visible = false
	bar.Parent = gui
	rounded(bar, 0.3)
	local size = Instance.new("UISizeConstraint")
	size.MinSize = Vector2.new(260, 64)
	size.MaxSize = Vector2.new(480, 100)
	size.Parent = bar
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = bar

	arrowButton("Previous", "<", 0, function()
		cycle(-1)
	end)
	arrowButton("Next", ">", 1, function()
		cycle(1)
	end)

	watchingLabel = text("Watching", bar, 36)
	watchingLabel.AnchorPoint = Vector2.new(0.5, 0)
	watchingLabel.Position = UDim2.fromScale(0.5, 0.06)
	watchingLabel.Size = UDim2.fromScale(0.56, 0.5)

	countLabel = text("AliveCount", bar, 24)
	countLabel.AnchorPoint = Vector2.new(0.5, 0)
	countLabel.Position = UDim2.fromScale(0.5, 0.58)
	countLabel.Size = UDim2.fromScale(0.56, 0.34)
	countLabel.TextColor3 = Color3.fromRGB(255, 220, 90)

	hintLabel = text("KeyHint", bar, 16)
	hintLabel.AnchorPoint = Vector2.new(0.5, 1)
	hintLabel.Position = UDim2.new(0.5, 0, 0, -4)
	hintLabel.Size = UDim2.new(0.6, 0, 0, 16)

	gui.Parent = localPlayer:WaitForChild("PlayerGui")
end

local function isAlive(player: Player): boolean
	return player:GetAttribute("RoundStatus") == "Alive"
end

-- Overview first (it frames the whole round for a player who never turns the camera), then every other
-- alive player with a character, in a stable order.
local function options(): { Target }
	local alive = {}
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer and isAlive(player) and player.Character then
			table.insert(alive, player)
		end
	end
	table.sort(alive, function(a, b)
		return a.UserId < b.UserId
	end)
	local list: { Target } = { "Overview" }
	for _, player in alive do
		table.insert(list, player)
	end
	return list
end

local function showLabels(state: Instance)
	if target == nil or target == "Overview" then
		watchingLabel.Text = if mode == "Watching" then "Spectating" else "Overview"
	else
		watchingLabel.Text = (target :: Player).DisplayName
	end
	local count = state:GetAttribute("AliveCount")
	countLabel.Text = if typeof(count) == "number" then `{count} left` else ""
	local input = UserInputService.PreferredInput
	hintLabel.Text = if input == Enum.PreferredInput.KeyboardAndMouse
		then "Q / E"
		elseif input == Enum.PreferredInput.Gamepad then "L1 / R1"
		else ""
end

local function positionsOfAlive(): { Vector3 }
	local positions = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if isAlive(player) and root and root:IsA("BasePart") then
			table.insert(positions, root.Position)
		end
	end
	return positions
end

-- Runs every frame while spectating. Re-applies the camera each frame, because the default camera
-- scripts (respawn) and RagdollController both set CameraSubject on the local character.
local function renderStep(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if target == "Overview" or target == nil then
		local goal = SpectateRules.overview(positionsOfAlive())
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
			if goal then
				camera.CFrame = goal
			end
		elseif goal then
			camera.CFrame = camera.CFrame:Lerp(goal, 1 - math.exp(-OVERVIEW_SMOOTHING * dt))
		end
		return
	end
	local character = (target :: Player).Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	-- A ragdolled character's head is the steadiest part to follow (same as RagdollController).
	local head = character:FindFirstChild("Head")
	local subject: Instance = if character:GetAttribute("Ragdolled") and head then head else humanoid
	if camera.CameraType ~= Enum.CameraType.Custom then
		camera.CameraType = Enum.CameraType.Custom
	end
	if camera.CameraSubject ~= subject then
		camera.CameraSubject = subject :: any
	end
end

local function onAction(_: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function startCamera()
	if cameraActive then
		return
	end
	cameraActive = true
	target = "Overview"
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, renderStep)
	ContextActionService:BindAction(ACTION_NEXT, function(name, inputState)
		if inputState == Enum.UserInputState.Begin then
			cycle(1)
		end
		return onAction(name, inputState)
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonR1)
	ContextActionService:BindAction(ACTION_PREVIOUS, function(name, inputState)
		if inputState == Enum.UserInputState.Begin then
			cycle(-1)
		end
		return onAction(name, inputState)
	end, false, Enum.KeyCode.Q, Enum.KeyCode.ButtonL1)
	bar.Visible = true
	target = SpectateRules.keep(options(), target) :: Target?
	showLabels(state)
end

local function stopCamera()
	banner.Visible = false
	bar.Visible = false
	if not cameraActive then
		return
	end
	cameraActive = false
	target = nil
	RunService:UnbindFromRenderStep(RENDER_STEP)
	ContextActionService:UnbindAction(ACTION_NEXT)
	ContextActionService:UnbindAction(ACTION_PREVIOUS)
	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

local function showBanner(token: number)
	banner.Visible = true
	bannerScale.Scale = 0.4
	TweenService:Create(bannerScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	task.delay(BANNER_SECONDS, function()
		if modeToken == token then
			banner.Visible = false
			startCamera()
		end
	end)
end

local function refresh()
	local newMode: SpectateRules.Mode = SpectateRules.mode(
		localPlayer:GetAttribute("RoundStatus"),
		state:GetAttribute("Phase"),
		state:GetAttribute("AliveCount")
	)
	if newMode ~= mode then
		mode = newMode
		modeToken += 1
		stopCamera()
		if mode == "Eliminated" then
			showBanner(modeToken)
		elseif mode == "Watching" then
			startCamera()
		end
	end
	if cameraActive then
		target = SpectateRules.keep(options(), target) :: Target?
		showLabels(state)
	end
end

cycle = function(step: number)
	if not cameraActive then
		return
	end
	target = SpectateRules.cycle(options(), target, step) :: Target?
	showLabels(state)
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal("RoundStatus"):Connect(refresh)
	player.CharacterAdded:Connect(function()
		task.defer(refresh)
	end)
end

function SpectateController.start()
	-- Waits in its own thread, so controllers started after this one don't wait for RoundState to replicate.
	task.spawn(function()
		build()
		state = ReplicatedStorage:WaitForChild("RoundState")
		state:GetAttributeChangedSignal("Phase"):Connect(refresh)
		state:GetAttributeChangedSignal("AliveCount"):Connect(refresh)
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
		for _, player in Players:GetPlayers() do
			watchPlayer(player)
		end
		Players.PlayerAdded:Connect(watchPlayer)
		Players.PlayerRemoving:Connect(function()
			task.defer(refresh)
		end)
		refresh()
	end)
end

return SpectateController
