# Rmp Systems Library

> **Reference only.** This is documentation for a module in the licensed kit (`third_party/LICENSES.md`). It is untested here: none of the kit's code has been run in Studio or in our CI. Nothing in `third_party/` goes into the game as is. To use a piece, open an issue for it, copy only what you need into `src/` with a one-line source comment, adapt it to our Config, Remotes and UI Kit, and write jest-roblox specs first (HANDOFF §1, §5). If anything below disagrees with HANDOFF.md or AGENTS.md, the repo rules win.

**Honesty label:** all code is **reviewed, not run in Studio**. It was checked with a structural checker (blocks, brackets, interpolation, deprecated APIs), parsed by Roblox LSP with zero syntax errors, and built into a place with Rojo 7.7. The specs in `tests/` have not been executed. Until they pass in Studio, the rubric gate "runs without errors / tests pass" is open and the score is capped at 5.0. Say so.

## Module contracts (the parts agents get wrong)

- **Net.** `Net.Handle(name, { rate = { burst, perSecond }, args = { validators }, handler })`. Order: rate limit -> arg count -> per-arg type/range -> handler (context checks, act). Extra args rejected. `exclusive` (default on) gives one in-flight request per player per remote. Rejections are scored (`Net.Violation`, `Net.GetViolationScore`), logged at most once per 30 s per player, never kicked on one. Validators: `T.integer`, `T.number`, `T.string(maxBytes, pattern)` (UTF-8 checked), `T.key(map)`, `T.oneOf`, `T.guid`, `T.vector3`, `T.array`, `T.instance`, `T.optional`. No `InvokeClient` exists anywhere.
- **PlayerData.** Lease `{Token, JobId, ExpiresAt}` (90 s) checked inside `UpdateAsync`; every save fenced by token; `ready`/`locked`/`failed`/`corrupt`/`newer` are distinct and only `ready` has a save path; staggered dirty-gated autosave that doubles as the lease heartbeat (30 s, clamped to lease/3); save + release on leave; `PlayerData.OnRelease(hook)` registers final writes on leave (Leaderboard uses it); parallel `BindToClose` waits for the saves and those hooks with a 26 s deadline (3 s in Studio); `findUnsavable` refuses NaN, infinity, Instances/Vector3, mixed or holed arrays before writing; `keyInfo` user ids and metadata passed through. `ProcessPurchaseAsync` records grant + `PurchaseId` + purchase log in the same document and write; returns `granted` only after the save. Studio switches (ServerStorage attributes): `TestProfileKey`, `SimulateLoadFailure`.
- **Receipts.** The only `ProcessReceipt`. Unknown product, absent player or unloaded profile -> `NotProcessedYet`. Paid grants force past a full bag. Limits and policy are checked at prompt time in `Shop.PromptProduct`, never by refusing a paid receipt. Retired products keep their entry. `Receipts.Granted` fires at most once per purchase, after the save (not for a redelivered receipt), so use it for announcements and analytics and keep anything the player owns in the grant.
- **Shop.** Soft-currency `Shop.Buy(key, qty)`: price from server config, affordability and bag space checked, then spend + grant with no yield. Passes: ownership cache from `UserOwnsGamePassAsync` (errors retried, never cached as "not owned"), updated by `PromptGamePassPurchaseFinished`. Prices on screen: `GetProductInfoAsync` on the client (see `examples/Shop.client.luau`).
- **EggHatch.** `computeFinals` (luck, pity counter, obtained once-items) feeds both the roll and `Eggs.GetOdds`, so display and roll cannot diverge. Luck has one function and one cap; paid luck sources and boosts are excluded for restricted players. `EffectiveLuck` attribute + `Eggs.OddsChanged` push keep open odds panels live. Boost preview returns numeric before/after and `atCap`. Boost products check `IsAtMaxLuck` and `CanAddTimedBoost` at prompt time; `GrantTimedBoost` always lands for a paid purchase (with the list full it extends or merges into an existing boost). Paid eggs (price currency `paid = true` or `paid` flag) are refused server-side when `ArePaidRandomItemsRestricted` is not exactly `false`; `restrictedNote` names the alternative (the example config gives a free quest path). Pity counters are saved. Hatched uniques carry `Paid` provenance.
- **Policy.** Two separate gates, `CanBuyPaidRandom` and `CanTradePaid`, fail closed (missing key, error, not fetched = restricted), retried in the background. `ForceRestrictedPolicy` ServerStorage attribute forces the restricted path in Studio.
- **Inventory.** Stable GUID per unique, never index-based; `CanAdd` before `Add`; `CanTrade(player, uid)` combines `tradable` with `Policy.CanTradePaid` for `Paid` items.
- **Codes / DailyRewards / Quests.** Mark-and-grant in one synchronous block after `Rewards.CanGrant`; refused (nothing marked) on a full bag. Codes: server-only list, normalised input, expiry by server UTC, one use per player, miss lockout by UserId. Daily: fixed UTC reset with offset, streak/grace as pure functions, countdown computed on the server. Quests: progress only from server code via `Quests.Report`.
- **Rebirth.** Closed-form geometric bulk cost and max, corrected to exact; registers the earn multiplier on its currency.
- **Leaderboard.** Profile is the truth; ordered store is an index. Studio uses `<storeName>_STUDIO` boards, like PlayerData. Writes every 120 s only when changed, plus once on leave from the detached profile; reads one page per board per 120 s, staggered; budget checked before both; monotonic boards never lower; weekly boards are a new store each Monday 00:00 UTC; `LogEncode` for simulator-scale numbers; `exclude` for bans and deletion requests.

## Decisions baked in (change consciously)

| Decision | Default | Why |
|---|---|---|
| Load failure | kick with a clear message | never play on defaults that could save over real data |
| Newer schema | refuse and kick | rolling updates would strip new fields |
| Day reset | 00:00 UTC + offset | honest countdown, every server agrees |
| Full bag on free reward | refuse, nothing marked | all-or-nothing |
| Full bag on paid receipt | grant anyway (force) | the player already paid |
| Rebirth | whole balance resets | the leftover is part of the trade |
| Timed luck boosts | expire in real time, offline too | simple and honest; state it in UI |
| Odds disclosure | on every egg, paid or not | removes the "is this paid?" grey zone |

## Testing in Studio

1. In the test place (`test.project.json`, so the specs stay out of the published place), run `require(game.ServerScriptService.RmpTests.Runner)()` from the command bar: expect `N passed, 0 failed`.
2. Play: change state, Stop, Play: it persists. `TestProfileKey = "a"`: fresh profile. `SimulateLoadFailure = true`: kicked, save untouched. Play/Stop/Play fast: the locked path behaves.
3. Two-client test (Test > Clients and Servers): no state leaks between players.
4. `ForceRestrictedPolicy = true`: paid eggs, luck products and the luck pass are refused server-side; free eggs show base-luck odds.
5. Fuzz remotes from a Studio-only server script with wrong types, NaN, huge strings, extra args and floods: `Invalid`/`TooFast`, nothing created from nothing (`roblox-anti-exploit-review`).
6. Purchases: Studio test purchases with real product ids; rejoin mid-purchase; check the purchase log in the profile.

## Exploits this library stops (and what it does not)

| Attack | Stopped by |
|---|---|
| Wrong types, NaN, infinity, fractions, long or invalid UTF-8 strings, extra args | `Net` validators |
| Remote floods / auto-clickers | `RateLimit` per remote per player, `exclusive` busy flag |
| Double submit / race to dupe | synchronous check-and-write, no yields, busy flag |
| Second server writing old data | lease + token fence in every `UpdateAsync` |
| Redelivered or concurrent receipts | `PurchaseId` recorded with the grant, `duplicate` path |
| Client-sent prices, odds, rewards, time | none accepted; all from server config and `os.time()` |
| Brute-forcing codes | rate limit + miss lockout by UserId |
| Restricted player buying paid random items via a side pop-up | gate in the server prompt path, not the UI |

## Not in the library yet

## Hard rules

- One `PlayerData`, one `Receipts.Start` (`ProcessReceipt`), one `Main` Script, one place that creates remotes (`Net`).
- Never edit migration steps after release; add a new one and bump `schemaVersion`.
- Never call `PlayerData.Get` inside a leaderboard `source` (use the profile argument).
- Never prompt a product with `id = 0`; never hard-code a Robux price.
- Treat policy facts as "as of October 2026" and tell the user to recheck the Creator Hub before shipping.
- Label results "reviewed, not run" until the specs and Play tests pass.

