--!strict
-- Rising Soup client view rules (#67). Pure: no services, no clock. RisingSoupController feeds it the
-- server time and the RoundState attributes SoupLevel and SoupNextRiseAt (#64) and draws the result.
-- Spec: tests/unit/shared/Soup/SoupView.spec.luau

local RisingSoupRules = require(script.Parent.Parent.Rounds.RisingSoup.RisingSoupRules)
local SoupFxConfig = require(script.Parent.SoupFxConfig)
local Types = require(script.Parent.Parent.Types)

export type ScreenState = "Hidden" | "In" | "Hold" | "Out"

type SurfaceConfig = SoupFxConfig.SurfaceConfig
type ScreenConfig = SoupFxConfig.ScreenConfig

local SoupView = {}

local function finite(x: any): boolean
	return typeof(x) == "number" and x == x and math.abs(x) ~= math.huge
end

-- True for a real number: not NaN, not infinite, not another type.
SoupView.finite = finite

-- When the rise under way started, or nil if none is. The server's schedule is periodic, so when it
-- announces the next rise the current one started one period earlier. This holds whatever order
-- SoupLevel and SoupNextRiseAt arrive in, and for a late joiner. Nil while SoupNextRiseAt still holds
-- the rise that just started (its new value hasn't arrived yet) or between rises.
function SoupView.riseStart(nextRiseAt: number?, now: number, riseEvery: number, riseSeconds: number): number?
	if not finite(nextRiseAt) then
		return nil
	end
	local startedAt = (nextRiseAt :: number) - riseEvery
	if startedAt <= now + 0.05 and now - startedAt < riseSeconds then
		return startedAt
	end
	return nil
end

-- The surface's height: linear from `from` to `to` over the rise, the same motion as the server's soup.
function SoupView.levelAt(from: number, to: number, startedAt: number, now: number, riseSeconds: number): number
	local progress = math.clamp((now - startedAt) / riseSeconds, 0, 1)
	return from + (to - from) * progress
end

-- Extra height after a rise lands: a damped wobble, drawn only (the server's level is the truth).
function SoupView.slosh(sinceLanded: number, cfg: SurfaceConfig): number
	if sinceLanded <= 0 or sinceLanded >= cfg.SloshSeconds then
		return 0
	end
	local decay = 1 - sinceLanded / cfg.SloshSeconds
	return cfg.SloshAmplitude * decay * decay * math.sin(sinceLanded * cfg.SloshHz * 2 * math.pi)
end

-- 0 to 1 through the warning window before the next rise, nil outside it.
function SoupView.warning(now: number, nextRiseAt: number?, seconds: number): number?
	if not finite(nextRiseAt) then
		return nil
	end
	local left = (nextRiseAt :: number) - now
	if left <= 0 or left > seconds then
		return nil
	end
	return 1 - left / seconds
end

-- Whole seconds left to the rise (3, 2, 1): the warning icon bounces each time this changes.
function SoupView.beat(now: number, nextRiseAt: number): number
	return math.ceil(nextRiseAt - now - 1e-9)
end

-- The surface colour: broth at rest, all the way to danger by the last beat (two thirds into the
-- window). `glow` picks the deeper red the Neon skin uses, which stays red under bloom.
function SoupView.tint(warning: number?, cfg: SurfaceConfig, glow: boolean?): Color3
	if not warning or warning <= 0 then
		return cfg.Broth
	end
	local danger = if glow then cfg.DangerGlow else cfg.Danger
	local t = math.min(1, warning * 1.5)
	if t >= 1 then
		return danger
	end
	return cfg.Broth:Lerp(danger, t)
end

-- The server's own check, shared: a root below the surface is souped.
function SoupView.isSouped(rootY: number, level: number): boolean
	return RisingSoupRules.isUnder(rootY, level)
end

-- Inside the bowl's radius, ignoring height.
function SoupView.inBowl(root: Vector3, centre: Vector3, radius: number): boolean
	local dx, dz = root.X - centre.X, root.Z - centre.Z
	return dx * dx + dz * dz <= radius * radius
end

-- A root becomes worth guessing about only once it has been seen at or above the surface inside the bowl
-- this round. That skips a stale position: the status and the level can arrive before the teleport.
function SoupView.arm(armed: boolean, root: Vector3, level: number, centre: Vector3, radius: number): boolean
	return armed or (root.Y >= level and SoupView.inBowl(root, centre, radius))
end

-- The client's souped guess: armed, inside the bowl and under the surface.
function SoupView.guess(armed: boolean, root: Vector3, level: number, centre: Vector3, radius: number): boolean
	return armed and SoupView.inBowl(root, centre, radius) and SoupView.isSouped(root.Y, level)
end

-- A guess the server didn't confirm: the player is still "Alive" `timeout` seconds after it. Drop it, so the
-- warning and a real splash come back.
function SoupView.guessStale(since: number, status: any, timeout: number): boolean
	return status == "Alive" and since >= timeout
end

-- The warning icon: during the window, but not over the souped card.
function SoupView.warningVisible(progress: number?, souped: boolean): boolean
	return progress ~= nil and not souped
end

-- True when the next rise (to `level + riseStep`) will put this root under: "you are next".
function SoupView.inDanger(rootY: number, level: number, riseStep: number): boolean
	return SoupView.isSouped(rootY, level + riseStep)
end

-- The yaw that turns a model's +Z toward `to` about the vertical axis through `from`.
function SoupView.faceYaw(from: Vector3, to: Vector3): number
	return math.atan2(to.X - from.X, to.Z - from.Z)
end

-- The top of a part's world bounding box (the server measures the soup the same way).
function SoupView.topOf(cframe: CFrame, size: Vector3): number
	local half = math.abs(cframe.RightVector.Y) * size.X
		+ math.abs(cframe.UpVector.Y) * size.Y
		+ math.abs(cframe.LookVector.Y) * size.Z
	return cframe.Position.Y + half / 2
end

-- The souped screen, `since` seconds after the splash. It waits for the plume's peak (DelaySeconds), so the
-- order is splash, then word. It leaves early once the player is eliminated (`eliminatedAt`, seconds after
-- the splash), so the spectate UI's ELIMINATED banner (#43) takes over.
function SoupView.screen(since: number?, eliminatedAt: number?, cfg: ScreenConfig): ScreenState
	if since == nil or since < cfg.DelaySeconds then
		return "Hidden"
	end
	local inEnd = cfg.DelaySeconds + cfg.InSeconds
	local outAt = inEnd + cfg.HoldSeconds
	if eliminatedAt then
		outAt = math.min(outAt, math.max(eliminatedAt, inEnd))
	end
	if since < inEnd then
		return "In"
	elseif since < outAt then
		return "Hold"
	elseif since < outAt + cfg.OutSeconds then
		return "Out"
	end
	return "Hidden"
end

-- The current theme's sound id for a named hook ("SoupWarn", "SoupRise", "SoupSplash"), from the round
-- definitions (#38). Nil until a Group-owned sound is added to the theme.
function SoupView.themeSound(definitions: { Types.RoundDefinition }, themeId: string?, name: string): number?
	if not themeId then
		return nil
	end
	for _, definition in definitions do
		if definition.theme.id == themeId then
			local ids = definition.theme.sfxIds
			return ids and ids[name] or nil
		end
	end
	return nil
end

return SoupView
