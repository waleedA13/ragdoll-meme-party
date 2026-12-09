--!strict
-- Rising Soup client view rules (#67). Pure: no services, no clock. RisingSoupController feeds it the
-- server time and the RoundState attributes SoupLevel and SoupNextRiseAt (#64) and draws the result.
-- Spec: tests/unit/shared/Soup/SoupView.spec.luau

local SoupFxConfig = require(script.Parent.SoupFxConfig)

export type ScreenState = "Hidden" | "In" | "Hold" | "Out"

type SurfaceConfig = SoupFxConfig.SurfaceConfig
type ScreenConfig = SoupFxConfig.ScreenConfig
type Theme = { id: string, sfxIds: { [string]: number }? }

local SoupView = {}

local function finite(x: any): boolean
	return typeof(x) == "number" and x == x and math.abs(x) ~= math.huge
end

-- When the rise that just set a new SoupLevel started: the announced SoupNextRiseAt if it's recent,
-- otherwise now (a late joiner has no announced time; a stale or future one means we missed a beat).
function SoupView.riseStart(announcedAt: number?, now: number, riseSeconds: number): number
	if announcedAt and finite(announcedAt) and announcedAt <= now and now - announcedAt < riseSeconds then
		return announcedAt
	end
	return now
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

-- The surface colour: broth at rest, shifting to the danger colour as the rise gets closer.
function SoupView.tint(warning: number?, cfg: SurfaceConfig): Color3
	if not warning or warning <= 0 then
		return cfg.Broth
	end
	if warning >= 1 then
		return cfg.Danger
	end
	return cfg.Broth:Lerp(cfg.Danger, warning)
end

-- The server's check (RisingSoupRules.isUnder): a root below the surface is souped.
function SoupView.isSouped(rootY: number, level: number): boolean
	return rootY < level
end

-- The souped screen, `since` seconds after the splash. It leaves early once the player is eliminated
-- (`eliminatedAt`, seconds after the splash), so the spectate UI's ELIMINATED banner (#43) takes over.
function SoupView.screen(since: number?, eliminatedAt: number?, cfg: ScreenConfig): ScreenState
	if since == nil then
		return "Hidden"
	end
	local outAt = cfg.InSeconds + cfg.HoldSeconds
	if eliminatedAt then
		outAt = math.min(outAt, math.max(eliminatedAt, cfg.InSeconds))
	end
	if since < cfg.InSeconds then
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
function SoupView.themeSound(definitions: { { theme: Theme } }, themeId: string?, name: string): number?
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
