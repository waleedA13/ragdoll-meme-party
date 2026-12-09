--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local SoupFxConfig = require(ReplicatedStorage.Shared.Soup.SoupFxConfig)
local SoupView = require(ReplicatedStorage.Shared.Soup.SoupView)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SoupView", function()
	describe("riseStart", function()
		it("starts the rise one rise period before SoupNextRiseAt, like the server's schedule", function()
			expect(SoupView.riseStart(60, 50.1, 10, 2)).toBe(50)
			expect(SoupView.riseStart(60, 51.9, 10, 2)).toBe(50)
		end)

		it("is nil when no rise is under way (a late joiner between rises)", function()
			expect(SoupView.riseStart(60, 53, 10, 2)).toBe(nil)
		end)

		it("is nil while SoupNextRiseAt still holds the last rise (it arrives after SoupLevel)", function()
			expect(SoupView.riseStart(50, 50.1, 10, 2)).toBe(nil)
		end)

		it("is nil for a missing or junk time", function()
			expect(SoupView.riseStart(nil, 50, 10, 2)).toBe(nil)
			expect(SoupView.riseStart(0 / 0, 50, 10, 2)).toBe(nil)
			expect(SoupView.riseStart(math.huge, 50, 10, 2)).toBe(nil)
		end)
	end)

	describe("finite", function()
		it("lets only real numbers through, so a NaN or infinite SoupLevel never moves the surface", function()
			expect(SoupView.finite(103)).toBe(true)
			expect(SoupView.finite(0 / 0)).toBe(false)
			expect(SoupView.finite(math.huge)).toBe(false)
			expect(SoupView.finite("103")).toBe(false)
		end)
	end)

	describe("levelAt", function()
		it("moves linearly from the old level to the new one over the rise, like the server", function()
			expect(SoupView.levelAt(100, 103, 10, 10, 2)).toBe(100)
			expect(SoupView.levelAt(100, 103, 10, 11, 2)).toBe(101.5)
			expect(SoupView.levelAt(100, 103, 10, 12, 2)).toBe(103)
		end)

		it("holds the new level after the rise and the old one before it", function()
			expect(SoupView.levelAt(100, 103, 10, 30, 2)).toBe(103)
			expect(SoupView.levelAt(100, 103, 10, 9, 2)).toBe(100)
		end)
	end)

	describe("slosh", function()
		it("wobbles above the level right after a rise lands, then settles to nothing", function()
			local cfg = SoupFxConfig.Surface
			expect(SoupView.slosh(0, cfg)).toBe(0)
			expect(SoupView.slosh(0.25 / cfg.SloshHz, cfg)).toBeGreaterThan(0)
			expect(SoupView.slosh(cfg.SloshSeconds, cfg)).toBe(0)
			expect(SoupView.slosh(cfg.SloshSeconds + 5, cfg)).toBe(0)
		end)

		it("never goes past its amplitude", function()
			local cfg = SoupFxConfig.Surface
			for t = 0, 1, 0.01 do
				expect(math.abs(SoupView.slosh(t, cfg))).toBeLessThan(cfg.SloshAmplitude + 1e-6)
			end
		end)
	end)

	describe("warning", function()
		it("is nil until the warning window opens", function()
			expect(SoupView.warning(50, 60, 3)).toBe(nil)
			expect(SoupView.warning(56.9, 60, 3)).toBe(nil)
		end)

		it("goes from 0 to 1 over the window", function()
			expect(SoupView.warning(57, 60, 3)).toBe(0)
			expect(SoupView.warning(58.5, 60, 3)).toBe(0.5)
		end)

		it("ends when the rise starts, and without a next rise", function()
			expect(SoupView.warning(60, 60, 3)).toBe(nil)
			expect(SoupView.warning(61, 60, 3)).toBe(nil)
			expect(SoupView.warning(58, nil, 3)).toBe(nil)
		end)

		it("ignores junk times", function()
			expect(SoupView.warning(58, (0 / 0) :: any, 3)).toBe(nil)
			expect(SoupView.warning(58, "soon" :: any, 3)).toBe(nil)
		end)
	end)

	describe("beat", function()
		it("counts whole seconds left to the rise, for a bounce on each one", function()
			expect(SoupView.beat(57.2, 60)).toBe(3)
			expect(SoupView.beat(58.0, 60)).toBe(2)
			expect(SoupView.beat(59.99, 60)).toBe(1)
		end)
	end)

	describe("tint", function()
		it("is the broth colour with no warning and the danger colour at the rise", function()
			local cfg = SoupFxConfig.Surface
			expect(SoupView.tint(nil, cfg)).toBe(cfg.Broth)
			expect(SoupView.tint(0, cfg)).toBe(cfg.Broth)
			expect(SoupView.tint(1, cfg)).toBe(cfg.Danger)
		end)

		it("shifts toward danger as the rise gets closer", function()
			local cfg = SoupFxConfig.Surface
			local half = SoupView.tint(0.5, cfg)
			local early = SoupView.tint(0.25, cfg)
			expect(early.G < cfg.Broth.G and early.G > cfg.Danger.G).toBe(true)
		end)

		it("is fully the danger colour by the last beat", function()
			local cfg = SoupFxConfig.Surface
			expect(SoupView.tint(2 / 3, cfg)).toBe(cfg.Danger)
		end)

		it("takes the glow to the red danger glow, which stays red under Neon", function()
			local cfg = SoupFxConfig.Surface
			expect(SoupView.tint(1, cfg, true)).toBe(cfg.DangerGlow)
			expect(SoupView.tint(nil, cfg, true)).toBe(cfg.Broth)
		end)

		it("keeps the broth red-orange, away from the points yellow", function()
			local hue = SoupFxConfig.Surface.Broth:ToHSV()
			expect(hue * 360).toBeLessThan(30)
		end)
	end)

	describe("isSouped", function()
		it("is true once the root is below the surface, like the server's check", function()
			expect(SoupView.isSouped(99.9, 100)).toBe(true)
			expect(SoupView.isSouped(100, 100)).toBe(false)
		end)
	end)

	describe("souped guess", function()
		local centre = Vector3.new(0, 100, -600)

		it("arms only once the root has been seen at or above the surface inside the bowl", function()
			expect(SoupView.arm(false, Vector3.new(5, 104, -600), 100, centre, 40)).toBe(true)
			expect(SoupView.arm(false, Vector3.new(5, 40, -600), 100, centre, 40)).toBe(false)
			expect(SoupView.arm(false, Vector3.new(0, 104, 0), 100, centre, 40)).toBe(false)
			expect(SoupView.arm(true, Vector3.new(5, 40, -600), 100, centre, 40)).toBe(true)
		end)

		it("never guesses for a root that hasn't been seen above the surface (stale lobby position)", function()
			expect(SoupView.guess(false, Vector3.new(5, 40, -600), 100, centre, 40)).toBe(false)
		end)

		it("guesses for an armed root under the surface inside the bowl, and not outside it", function()
			expect(SoupView.guess(true, Vector3.new(5, 99, -600), 100, centre, 40)).toBe(true)
			expect(SoupView.guess(true, Vector3.new(5, 101, -600), 100, centre, 40)).toBe(false)
			expect(SoupView.guess(true, Vector3.new(0, 99, 0), 100, centre, 40)).toBe(false)
		end)

		it("drops a guess the server didn't confirm: still Alive after the timeout", function()
			expect(SoupView.guessStale(1.6, "Alive", 1.5)).toBe(true)
			expect(SoupView.guessStale(1.2, "Alive", 1.5)).toBe(false)
			expect(SoupView.guessStale(3, "Eliminated", 1.5)).toBe(false)
		end)

		it("waits a little longer than the server's knock-out delay", function()
			expect(SoupFxConfig.Splash.GuessSeconds).toBeGreaterThan(Config.RisingSoup.OutDelaySeconds)
		end)
	end)

	describe("warningVisible", function()
		it("shows the warning icon in the window, but not over the souped card", function()
			expect(SoupView.warningVisible(0.5, false)).toBe(true)
			expect(SoupView.warningVisible(0.5, true)).toBe(false)
			expect(SoupView.warningVisible(nil, false)).toBe(false)
		end)
	end)

	describe("inDanger", function()
		it("is true when the next rise will reach the root", function()
			expect(SoupView.inDanger(104, 100, 3)).toBe(false)
			expect(SoupView.inDanger(102.5, 100, 3)).toBe(true)
		end)
	end)

	describe("faceYaw", function()
		it("turns +Z toward the target about the vertical axis", function()
			local yaw = SoupView.faceYaw(Vector3.zero, Vector3.new(10, 50, 0))
			local look = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(0, 0, 1))
			expect(look.X).toBeCloseTo(1, 5)
			expect(SoupView.faceYaw(Vector3.zero, Vector3.new(0, 0, 10))).toBeCloseTo(0, 5)
		end)
	end)

	describe("topOf", function()
		it("is the top of the world bounding box, for an upright Cylinder too", function()
			local upright = CFrame.new(0, 76, 0) * CFrame.Angles(0, 0, math.rad(90))
			expect(SoupView.topOf(upright, Vector3.new(48, 70, 70))).toBeCloseTo(100, 5)
			expect(SoupView.topOf(CFrame.new(0, 10, 0), Vector3.new(4, 2, 4))).toBe(11)
		end)
	end)

	describe("screen", function()
		local cfg = SoupFxConfig.Screen
		local inAt = cfg.DelaySeconds

		it("waits for the plume's peak, then pops in, holds and leaves on its own", function()
			expect(SoupView.screen(0, nil, cfg)).toBe("Hidden")
			expect(SoupView.screen(inAt, nil, cfg)).toBe("In")
			expect(SoupView.screen(inAt + cfg.InSeconds + 0.01, nil, cfg)).toBe("Hold")
			expect(SoupView.screen(inAt + cfg.InSeconds + cfg.HoldSeconds + 0.01, nil, cfg)).toBe("Out")
			expect(SoupView.screen(inAt + cfg.InSeconds + cfg.HoldSeconds + cfg.OutSeconds + 0.01, nil, cfg)).toBe(
				"Hidden"
			)
		end)

		it("hands over to the spectate banner as soon as the player is eliminated", function()
			local at = inAt + cfg.InSeconds + 0.01
			expect(SoupView.screen(at, at, cfg)).toBe("Out")
			expect(SoupView.screen(at + cfg.OutSeconds + 0.01, at, cfg)).toBe("Hidden")
		end)

		it("finishes popping in before it leaves", function()
			expect(SoupView.screen(inAt + 0.1, 0.05, cfg)).toBe("In")
			expect(SoupView.screen(inAt + cfg.InSeconds + 0.01, 0.05, cfg)).toBe("Out")
		end)

		it("is hidden without a souped time", function()
			expect(SoupView.screen(nil, nil, cfg)).toBe("Hidden")
		end)
	end)

	describe("themeSound", function()
		local definitions: { any } = {
			{ id = "RisingSoup", theme = { id = "Noodle", sfxIds = { SoupSplash = 123 } } },
			{ id = "HotPotato", theme = { id = "Potato" } },
		}

		it("gives the theme's sound id for a hook", function()
			expect(SoupView.themeSound(definitions :: any, "Noodle", "SoupSplash")).toBe(123)
		end)

		it("is nil for a missing sound, a theme without sounds or an unknown theme", function()
			expect(SoupView.themeSound(definitions :: any, "Noodle", "SoupWarn")).toBe(nil)
			expect(SoupView.themeSound(definitions :: any, "Potato", "SoupSplash")).toBe(nil)
			expect(SoupView.themeSound(definitions :: any, nil, "SoupSplash")).toBe(nil)
		end)
	end)

	describe("config", function()
		it("keeps steam inside the mobile particle budget", function()
			local steam = SoupFxConfig.Steam
			expect(steam.TouchRate * steam.LifetimeMax).toBeLessThan(steam.TouchMaxLive + 1)
			expect(steam.Rate * steam.LifetimeMax).toBeLessThan(steam.MaxLive + 1)
		end)

		it("keeps steam and bubbles from every vent inside the budget", function()
			local steam, warn = SoupFxConfig.Steam, SoupFxConfig.Warning
			expect(steam.Vents * steam.TouchRate * steam.LifetimeMax).toBeLessThan(steam.TouchMaxLive + 1)
			expect(steam.Vents * steam.Rate * steam.LifetimeMax).toBeLessThan(steam.MaxLive + 1)
			expect(steam.Vents * warn.BubblesPerBeat).toBeLessThan(warn.BubbleMaxLive + 1)
		end)
	end)
end)
