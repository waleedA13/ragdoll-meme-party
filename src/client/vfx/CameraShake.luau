-- Adapted from third_party/rmp-kit/code/vfx/src/RmpVFX_Abilities.luau (licensed, see third_party/LICENSES.md)
--!strict
-- Shakes the local camera only: trauma that decays (felt shake = trauma squared), smoothstep falloff
-- with distance from the source, applied after the camera scripts each frame so it never accumulates.
-- Off under VfxCore.Settings.reducedMotion, scaled by VfxCore.Settings.shakeScale.
-- Intensity 0..1: 0.12 a shove hit, 0.35 an explosion. Duration 0.15 to 0.4 s.
-- Spec: tests/unit/client/vfx/CameraShake.spec.luau

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local VfxCore = require(script.Parent.VfxCore)

local CameraShake = {}

export type ShakeOptions = {
	position: Vector3?, -- world source: falls off with distance from the camera
	near: number?, -- full strength inside this many studs (default 30)
	far: number?, -- nothing beyond this many studs (default 150)
	frequency: number?, -- Hz of the noise (default 16)
}

type Shake = { amp: number, t0: number, dur: number, freq: number, seed: number }
local shakes: { Shake } = {}
local BIND = "VfxCameraShake"
local bound = false
local MAX_PITCH = math.rad(1.6)
local MAX_YAW = math.rad(1.6)
local MAX_ROLL = math.rad(0.9)

local function finite(x: number): boolean
	return x == x and math.abs(x) ~= math.huge
end

-- 1 inside `near`, 0 from `far` on, smoothstep between.
function CameraShake.falloff(distance: number, near: number, far: number): number
	local u = math.clamp((distance - near) / math.max(1, far - near), 0, 1)
	return 1 - u * u * (3 - 2 * u)
end

-- The pitch, yaw and roll to add at time `now`. Drops shakes that have ended.
function CameraShake.angles(now: number): (number, number, number)
	local p, y, r = 0, 0, 0
	for i = #shakes, 1, -1 do
		local sh = shakes[i]
		local u = (now - sh.t0) / sh.dur
		if u >= 1 then
			table.remove(shakes, i)
		else
			local k = (sh.amp * (1 - u)) ^ 2
			local tt = (now - sh.t0) * sh.freq
			p += k * math.noise(sh.seed, tt, 0.5)
			y += k * math.noise(sh.seed + 17.3, tt, 0.5)
			r += k * math.noise(sh.seed + 41.7, tt, 0.5)
		end
	end
	return math.clamp(p, -1, 1) * MAX_PITCH, math.clamp(y, -1, 1) * MAX_YAW, math.clamp(r, -1, 1) * MAX_ROLL
end

local function renderStep()
	local pitch, yaw, roll = CameraShake.angles(os.clock())
	local cam = Workspace.CurrentCamera
	if cam and #shakes > 0 then
		cam.CFrame *= CFrame.Angles(pitch, yaw, roll)
	end
	if #shakes == 0 and bound then
		bound = false
		RunService:UnbindFromRenderStep(BIND)
	end
end

-- Starts a shake. Returns false when it does nothing (reduced motion, too weak, too far, bad numbers).
function CameraShake.shake(intensity: number, duration: number, options: ShakeOptions?): boolean
	local settings = VfxCore.Settings
	if settings.reducedMotion or not finite(intensity) or not finite(duration) then
		return false
	end
	if intensity <= 0 or duration <= 0 then
		return false
	end
	local opts: ShakeOptions = options or {}
	local amp = math.clamp(intensity, 0, 1) * math.clamp(settings.shakeScale, 0, 1)
	local cam = Workspace.CurrentCamera
	if opts.position and cam then
		amp *= CameraShake.falloff((cam.CFrame.Position - opts.position).Magnitude, opts.near or 30, opts.far or 150)
	end
	if amp <= 0.01 then
		return false
	end
	table.insert(
		shakes,
		{ amp = amp, t0 = os.clock(), dur = duration, freq = opts.frequency or 16, seed = math.random() * 100 }
	)
	-- only a client has a render step to bind to
	if not bound and RunService:IsClient() then
		bound = true
		RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, renderStep)
	end
	return true
end

function CameraShake.activeCount(): number
	return #shakes
end

function CameraShake.clear()
	table.clear(shakes)
end

return CameraShake
