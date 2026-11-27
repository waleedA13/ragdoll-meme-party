--!strict
-- Shows the current round phase and a countdown at the top of the screen.
-- Reads the server's ReplicatedStorage.RoundState attributes (see src/server/services/RoundService.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RoundText = require(ReplicatedStorage.Shared.Round.RoundText)

local RoundHudController = {}

local function label(name: string, size: UDim2, position: UDim2, maxTextSize: number, parent: Instance): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Size = size
	text.Position = position
	text.BackgroundTransparency = 1
	text.Text = ""
	text.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextScaled = true
	text.Parent = parent

	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxTextSize
	limit.MinTextSize = 14
	limit.Parent = text

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(20, 20, 30)
	stroke.Parent = text
	return text
end

-- Builds the HUD in code: a rounded pill at the top-centre, inside the device safe area.
local function build(): (TextLabel, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = "RoundHud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, 8)
	pill.Size = UDim2.fromScale(0.42, 0.13)
	pill.BackgroundColor3 = Color3.fromRGB(25, 25, 40)
	pill.BackgroundTransparency = 0.25
	pill.Parent = gui

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MinSize = Vector2.new(170, 64)
	sizeLimit.MaxSize = Vector2.new(320, 110)
	sizeLimit.Parent = pill

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = pill

	local phase = label("Phase", UDim2.new(1, -16, 0.55, 0), UDim2.fromOffset(8, 4), 48, pill)
	local timer = label("Countdown", UDim2.new(1, -16, 0.38, 0), UDim2.new(0, 8, 0.58, 0), 30, pill)
	timer.TextColor3 = Color3.fromRGB(255, 220, 90)

	gui.Parent = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	return phase, timer
end

function RoundHudController.start()
	-- Waits in its own thread, so controllers started after this one don't wait for RoundState to replicate.
	task.spawn(function()
		local phaseLabel, countdownLabel = build()
		local state = ReplicatedStorage:WaitForChild("RoundState") :: Folder

		local function showPhase()
			local phase = state:GetAttribute("Phase")
			if typeof(phase) == "string" then
				phaseLabel.Text = RoundText.label(phase)
			end
		end
		state:GetAttributeChangedSignal("Phase"):Connect(showPhase)
		showPhase()

		-- PhaseEndsAt is server time, so compare it with the server clock, not the local one.
		-- The text only changes once a second, so it's set only when it changes.
		local shown = ""
		RunService.Heartbeat:Connect(function()
			local endsAt = state:GetAttribute("PhaseEndsAt")
			if typeof(endsAt) == "number" then
				local text = RoundText.countdown(endsAt - Workspace:GetServerTimeNow())
				if text ~= shown then
					shown = text
					countdownLabel.Text = text
				end
			end
		end)
	end)
end

return RoundHudController
