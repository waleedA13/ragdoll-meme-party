--!strict
-- What the party shop shows (#142). Placeholder items and prices until the Week 3 cosmetics exist.
-- Display only: nothing here is a developer product yet. Before the crate can be bought, a backend issue
-- must add receipts and hide it where PolicyService says paid random items are restricted.

export type Drop = { Name: string, Percent: number }
export type Offer = { Name: string, Tagline: string, Robux: number, Crates: number }

local ShopCatalog = {}

ShopCatalog.Featured = {
	Name = "Mystery Party Crate",
	Tagline = "Unlock silly ragdoll cosmetics!",
	-- Most to least likely; the odds must add up to 100 (spec-checked) because Roblox requires shown odds.
	Drops = {
		{ Name = "Duck Hat", Percent = 48 },
		{ Name = "Confetti Trail", Percent = 35 },
		{ Name = "Flop Emote", Percent = 13 },
		{ Name = "Banana Peel", Percent = 3 },
		{ Name = "Rainbow Ragdoll", Percent = 0.8 },
		{ Name = "???", Percent = 0.2 },
	} :: { Drop },
	Offers = {
		{ Name = "HatBundle", Tagline = "With Exclusive Hat!", Robux = 1499, Crates = 1 },
		{ Name = "Ten", Tagline = "x10 Crates", Robux = 799, Crates = 10 },
		{ Name = "Three", Tagline = "x3", Robux = 249, Crates = 3 },
		{ Name = "One", Tagline = "x1", Robux = 99, Crates = 1 },
	} :: { Offer },
}

ShopCatalog.RankUp = { Name = "Rank Up!", Tagline = "Better crates!", Robux = 169 }

-- When the crate event ends (Unix time), or nil for no event. Leave it nil until live ops sets a real date:
-- a made-up date reads as "buy before then" (Roblox: every timer is real). No end means no countdown, and the
-- shop also hides it once the end has passed. Example: DateTime.fromUniversalTime(2026, 12, 20).UnixTimestamp
ShopCatalog.EVENT_ENDS = nil :: number?

-- The offer with the lowest Robux per crate, computed so the "BEST VALUE" tag can't drift from the prices.
function ShopCatalog.bestValue(offers: { Offer }): Offer?
	local best: Offer? = nil
	for _, offer in offers do
		if best == nil or offer.Robux / offer.Crates < best.Robux / best.Crates then
			best = offer
		end
	end
	return best
end

function ShopCatalog.percentText(percent: number): string
	local text = string.format("%.2f", percent):gsub("0+$", ""):gsub("%.$", "")
	return `{text}%`
end

function ShopCatalog.countdownText(seconds: number): string
	local left = math.max(0, math.floor(seconds))
	local days = left // 86400
	local hours = (left // 3600) % 24
	local minutes = (left // 60) % 60
	return string.format("%d:%02d:%02d:%02d", days, hours, minutes, left % 60)
end

return ShopCatalog
