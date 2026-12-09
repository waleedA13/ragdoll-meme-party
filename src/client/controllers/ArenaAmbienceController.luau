--!strict
-- Ambient life in the round arenas (#139). Client only, decoration only: nothing here is sent anywhere.
--  * Drift: Models the arena builders tag AmbientDrift (the Slip-and-Slide clouds) sway slowly around where
--    they were built. Collected once and from tag signals (never a world scan), at most Tuning.MaxDrifting,
--    moved Tuning.DriftHz times a second on the server clock (every client sees the same sky), and held still
--    under the player's Reduce Motion setting. The loop stops when the last one is gone.
--  * Splash: a player whose root drops through the line over a part tagged SplashPool gets a VFX kit
--    ImpactBurst in the splash palette at the surface. Checked Tuning.SplashHz times a second over the player
--    list, limited per player and per second (ArenaAmbience.allow), inside VfxCore's particle budget.
-- Rules: src/shared/Arena/ArenaAmbience.luau.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArenaAmbience = require(ReplicatedStorage.Shared.Arena.ArenaAmbience)
local ImpactBurst = require(script.Parent.Parent.vfx.ImpactBurst)

local T = ArenaAmbience.Tuning

local ArenaAmbienceController = {}

type Drifter = { model: Model, base: CFrame, amplitude: number, period: number, phase: number, still: boolean }
type Pool = { part: BasePart, bounds: ArenaAmbience.Pool }

local drifters: { Drifter } = {}
local driftConn: RBXScriptConnection? = nil
local pools: { Pool } = {}
local splashing = false
local lastRoot: { [Player]: Vector3 } = {}
local limiter = ArenaAmbience.newLimiter()

local function numberAttribute(inst: Instance, name: string, default: number): number
	local value = inst:GetAttribute(name)
	return if type(value) == "number" and value == value then value else default
end

local function stepDrift()
	local now = Workspace:GetServerTimeNow()
	local reduced = GuiService.ReducedMotionEnabled
	for _, d in drifters do
		if reduced then
			if not d.still then
				d.model:PivotTo(d.base)
				d.still = true
			end
		else
			d.model:PivotTo(d.base * CFrame.new(ArenaAmbience.driftOffset(now, d.amplitude, d.period, d.phase)))
			d.still = false
		end
	end
end

local function addDrifter(inst: Instance)
	if not inst:IsA("Model") or #drifters >= T.MaxDrifting then
		return
	end
	for _, d in drifters do
		if d.model == inst then
			return
		end
	end
	table.insert(drifters, {
		model = inst,
		base = inst:GetPivot(),
		amplitude = numberAttribute(inst, "DriftAmplitude", T.DefaultAmplitude),
		period = numberAttribute(inst, "DriftPeriod", T.DefaultPeriod),
		phase = numberAttribute(inst, "DriftPhase", 0),
		still = true,
	})
	if not driftConn then
		local elapsed = 0
		driftConn = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 1 / T.DriftHz then
				elapsed = 0
				stepDrift()
			end
		end)
	end
end

local function removeDrifter(inst: Instance)
	for i, d in drifters do
		if d.model == inst then
			table.remove(drifters, i)
			if inst.Parent then
				d.model:PivotTo(d.base) -- untagged but still there: put it back
			end
			break
		end
	end
	if #drifters == 0 and driftConn then
		driftConn:Disconnect()
		driftConn = nil
	end
end

local function splashStep()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			lastRoot[player] = nil
			continue
		end
		local position = root.Position
		local previous = lastRoot[player]
		lastRoot[player] = position
		if not previous then
			continue
		end
		for _, pool in pools do
			if
				ArenaAmbience.crossedIn(pool.bounds, previous, position)
				and ArenaAmbience.allow(limiter, player.UserId, now)
			then
				local surface = Vector3.new(position.X, pool.bounds.surfaceY + 0.2, position.Z)
				ImpactBurst.play(surface, Vector3.yAxis, {
					palette = "splash",
					scale = T.SplashScale,
					important = player == Players.LocalPlayer, -- your own landing always shows
				})
				break
			end
		end
	end
end

local function addPool(inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	table.insert(pools, { part = inst, bounds = ArenaAmbience.poolOf(inst.CFrame, inst.Size) })
	if splashing then
		return
	end
	splashing = true
	task.spawn(function()
		while #pools > 0 do
			splashStep()
			task.wait(1 / T.SplashHz)
		end
		table.clear(lastRoot)
		splashing = false
	end)
end

local function removePool(inst: Instance)
	for i, pool in pools do
		if pool.part == inst then
			table.remove(pools, i)
			return
		end
	end
end

function ArenaAmbienceController.start()
	CollectionService:GetInstanceAddedSignal(T.DriftTag):Connect(addDrifter)
	CollectionService:GetInstanceRemovedSignal(T.DriftTag):Connect(removeDrifter)
	CollectionService:GetInstanceAddedSignal(T.SplashTag):Connect(addPool)
	CollectionService:GetInstanceRemovedSignal(T.SplashTag):Connect(removePool)
	for _, inst in CollectionService:GetTagged(T.DriftTag) do
		addDrifter(inst)
	end
	for _, inst in CollectionService:GetTagged(T.SplashTag) do
		addPool(inst)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRoot[player] = nil
		ArenaAmbience.forget(limiter, player.UserId)
	end)
end

return ArenaAmbienceController
