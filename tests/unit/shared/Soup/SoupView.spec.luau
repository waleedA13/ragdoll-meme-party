--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SoupFxConfig = require(ReplicatedStorage.Shared.Soup.SoupFxConfig)
local SoupView = require(ReplicatedStorage.Shared.Soup.SoupView)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SoupView", function()
	describe("riseStart", function()
		it("starts the rise at the announced time when it arrives on time", function()
			expect(SoupView.riseStart(50, 50.1, 2)).toBe(50)
		end)

		it("starts now when there was no announced time (joined mid-round)", function()
			expect(SoupView.riseStart(nil, 50.1, 2)).toBe(50.1)
		end)

		it("starts now when the announced time is a whole rise old or still ahead", function()
			expect(SoupView.riseStart(40, 50, 2)).toBe(50)
			expect(SoupView.riseStart(60, 50, 2)).toBe(50)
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
			expect(half.G < cfg.Broth.G and half.G > cfg.Danger.G).toBe(true)
		end)
	end)

	describe("isSouped", function()
		it("is true once the root is below the surface, like the server's check", function()
			expect(SoupView.isSouped(99.9, 100)).toBe(true)
			expect(SoupView.isSouped(100, 100)).toBe(false)
		end)
	end)

	describe("screen", function()
		local cfg = SoupFxConfig.Screen

		it("pops in, holds, then leaves on its own", function()
			expect(SoupView.screen(0, nil, cfg)).toBe("In")
			expect(SoupView.screen(cfg.InSeconds + 0.01, nil, cfg)).toBe("Hold")
			expect(SoupView.screen(cfg.InSeconds + cfg.HoldSeconds + 0.01, nil, cfg)).toBe("Out")
			expect(SoupView.screen(cfg.InSeconds + cfg.HoldSeconds + cfg.OutSeconds + 0.01, nil, cfg)).toBe("Hidden")
		end)

		it("hands over to the spectate banner as soon as the player is eliminated", function()
			local at = cfg.InSeconds + 0.01
			expect(SoupView.screen(at, at, cfg)).toBe("Out")
			expect(SoupView.screen(at + cfg.OutSeconds + 0.01, at, cfg)).toBe("Hidden")
		end)

		it("finishes popping in before it leaves", function()
			expect(SoupView.screen(0.1, 0.05, cfg)).toBe("In")
			expect(SoupView.screen(cfg.InSeconds + 0.01, 0.05, cfg)).toBe("Out")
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
	end)
end)
