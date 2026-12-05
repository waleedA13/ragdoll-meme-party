-- Adapted from third_party/rmp-kit/code/vfx/src/RmpVFX_Abilities.luau (licensed, see third_party/LICENSES.md)
--!strict
-- Hit-stop: freezes animation tracks for a few frames on contact (50 to 90 ms is the usual range,
-- capped by Config.Vfx.MaxHitStopSeconds), then restores the speed each track had before the first
-- overlapping stop. Off under VfxCore.Settings.reducedMotion.
-- Spec: tests/unit/client/vfx/HitStop.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local VfxCore = require(script.Parent.VfxCore)

local HitStop = {}

export type HitStopOptions = {
	speed: number?, -- playback speed during the stop (default 0 = freeze)
	catchUp: boolean?, -- afterwards play faster for the same time so the clip ends on schedule
}

type Frozen = { speed: number, token: number }
local frozen: { [AnimationTrack]: Frozen } = setmetatable({}, { __mode = "k" }) :: any
local stopToken = 0

function HitStop.clampDuration(duration: number): number
	return math.min(duration, Config.Vfx.MaxHitStopSeconds)
end

-- Accepts one track, a list of tracks, or an Animator (all its playing tracks).
function HitStop.freeze(
	tracks: AnimationTrack | { AnimationTrack } | Animator,
	duration: number,
	options: HitStopOptions?
)
	if VfxCore.Settings.reducedMotion or duration ~= duration or duration <= 0 then
		return
	end
	local opts: HitStopOptions = options or {}
	local d = HitStop.clampDuration(duration)
	local list: { AnimationTrack }
	if typeof(tracks) == "Instance" then
		if tracks:IsA("Animator") then
			list = (tracks :: Animator):GetPlayingAnimationTracks()
		elseif tracks:IsA("AnimationTrack") then
			list = { tracks :: AnimationTrack }
		else
			return
		end
	else
		list = tracks :: { AnimationTrack }
	end
	stopToken += 1
	local token = stopToken
	local slow = math.max(0, opts.speed or 0)
	for _, tr in list do
		if tr.IsPlaying then
			local f = frozen[tr]
			if f then
				f.token = token -- overlapping stop: keep the original speed, extend the freeze
			else
				frozen[tr] = { speed = tr.Speed, token = token }
			end
			tr:AdjustSpeed(slow)
		end
	end
	task.delay(d, function()
		for _, tr in list do
			local f = frozen[tr]
			if f and f.token == token then
				frozen[tr] = nil
				if tr.IsPlaying then
					if opts.catchUp and f.speed > 0 then
						-- run fast for the same time to land the clip back on schedule
						tr:AdjustSpeed(f.speed * (2 - slow))
						task.delay(d, function()
							if tr.IsPlaying and frozen[tr] == nil then
								tr:AdjustSpeed(f.speed)
							end
						end)
					else
						tr:AdjustSpeed(f.speed)
					end
				end
			end
		end
	end)
end

return HitStop
