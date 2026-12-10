# RMP kit catalogue

A library of ready-made code, animations and art. **Nothing here is in the game, and the code is untested:** none of it has run in Studio or in our CI, and the kit's own specs were never executed. Plan a full test pass for every piece you bring in, above all PlayerData session locking and Receipts idempotency. Rojo doesn't sync `third_party/`, and stylua, selene and jest don't check it. To use a piece, open an issue for it, copy it into `src/` (or upload it to the Group in Studio), adapt it to our Config, Remotes and UI Kit, and write its specs there. Start every copied file with a one-line source comment (see [../LICENSES.md](../LICENSES.md)). The module READMEs are reference docs only; the repo rules come first. Licence: [LICENSE.md](LICENSE.md) and [LICENSE-assets.txt](LICENSE-assets.txt), word for word.

Before you pull a piece in, check it against the vault's Art Direction and UI Kit notes (#140). The kit has its own look, so it can clash with ours.

## Code (`code/`)

Each folder has a `README.md` (how the module is meant to be used), `src/`, and `examples/` showing the wiring. Module names start with `Rmp`.

| Folder | What it is | Would go in | Role |
|---|---|---|---|
| `systems/src/Server/PlayerData.luau` | Session-locked player data with retries, autosave, `BindToClose` and migrations | `src/server/services/` | backend |
| `systems/src/Server/Currency.luau`, `Shop.luau`, `Receipts.luau` | Server-owned currency, a soft-currency shop, and a `ProcessReceipt` router for dev products | `src/server/services/` | backend |
| `systems/src/Server/Inventory.luau`, `EggHatch.luau`, `Rewards.luau` | Item inventory with GUIDs, weighted egg hatching, reward granting | `src/server/services/` | backend |
| `systems/src/Server/Codes.luau`, `DailyRewards.luau`, `Quests.luau`, `Rebirth.luau`, `Leaderboard.luau`, `Policy.luau` | Redeem codes with lockout, daily streaks, quests, rebirth, ordered-DataStore leaderboards, PolicyService checks | `src/server/services/` | backend |
| `systems/src/Shared/Net.luau`, `RateLimit.luau` | Typed remotes with argument checks, and a per-player rate limiter | `src/shared/` (next to `Remotes.luau`) | backend |
| `systems/src/Shared/Signal.luau`, `Janitor.luau`, `Odds.luau`, `Feedback.luau` | Small utilities: signals, cleanup, odds tables (2026 disclosure rules), client feedback helper | `src/shared/` | backend |
| `systems/src/Config/` | Example config and server-only secrets (example codes only, no real keys) | `src/shared/Config.luau` and `ServerStorage` | backend |
| `systems/tests/` | Specs for every module above, TestEZ-style with their own runner, never run | port only the spec bodies into jest-roblox specs in `tests/unit/`; drop `Runner.luau` (its `getfenv`/`setfenv` fail our backdoor scan) | backend |
| `ui/src/` | Menu kit: theme, components, icons, controller (shop, codes, rebirth, settings, daily, HUD) | `src/client/` only through a front-end design issue; our UI Kit (#140) comes first | front-end design |
| `tutorial/src/RmpTutorial.luau` | First-time player tutorial: guide arrows, stuck hints, skip and resume, funnel events. **Moved in (#163)** as `src/shared/Tutorial/` (steps, progress, view), `TutorialService` and `TutorialController`; the beam, highlight, prompt tag, device text, reset and reward code stay here. Skipping is allowed from the start (no `skipAfterSteps`), and `Reset` and reopening new steps were dropped (no saved progress yet) | `src/client/controllers/` + server part | client & content |
| `vfx/src/` | Slashes, impacts, projectiles, auras, telegraphs, shields, camera shake, hit-stop | `src/client/` one module per effect | front-end design |
| `sfx/src/RmpSFX.luau` | Pooled, layered sound module. It ships with placeholder ids only; every real id needs a licensed source. **Moved in (#162)** as `src/client/sfx/Sfx.luau` plus `src/shared/Audio/SoundManifest.luau`. Stay here: all of the kit's sound defs (sword, ability, outcome, footstep, UI) and its marker maps, `playUI`, `bindAnimator` with `autoUnbind` and `onPlay`, inline rolloff tables and `Rolloff.mode`, preload-all, the client-only warning, the `Config` table (now `SoundManifest.Settings`) and `examples/SwordSFXClient.client.luau` (HANDOFF §3 says why) | `src/client/` | client & content |

## Animations (`animations/`)

9 R15 clips as `.rbxmx` KeyframeSequences (keyframes only, no scripts). Upload them to the Group in Studio (HANDOFF §6) before use. `CATALOG.csv` lists frames, loop flag, priority and event markers; `_sheet.png` shows 8 key poses; `PIPELINE.md` and `_rig/rig_spec.json` describe the rig.

| Category | Clips |
|---|---|
| Locomotion | Idle, Walk, Run, Sprint, Jump |
| Combat | SwordLight1, SwordLight3, SwordHeavy, SwordParry |

## Models (`assets/models/`)

46 low-poly `.glb` models with a preview strip each. Import with Studio's 3D Importer, then publish to the Group. Full list with triangle counts and sizes in studs: `assets/models/CATALOG.csv`.

| Kit | Models |
|---|---|
| Props | Barrel_01, Barrel_04, Crate_01, Crate_08, Sign_01 (arrow), Sign_02 (star), Lantern_01, PipeRun_01, PipeRun_06, Valve_01 |
| Modular | Arch_01, Fence_01 (picket), Fence_02 (rail), Pillar_01 (stone), Pillar_02 (wood), Stairs_01, Stairs_11, WallStraight_01, WallDoor_01 |
| Nature | Boulder_01, Boulder_13, Rock_01, Rock_05, PineTree_01, PineTree_03 |
| Emblems (rewards) | Coin_01, Coin_04, Gem_01, Medal_01, Badge_01 |
| Furniture | Banner_01, Bed_01, Cauldron_01, Chair_01, Chest_01, Table_01 |
| Weapons | Axe_01, Broadsword_01, Dagger_01, Katana_01, Longsword_01, Scimitar_01, Staff_01, HeaterShield_01, KiteShield_02, RoundShield_01 |

## Materials (`assets/materials/`)

12 seamless 1024 px PBR sets (`Color`, `Color_Neutral` for tinting, `Normal`, `Roughness`, `Metalness`) with a `meta.json` giving the `MaterialVariant` base material and studs per tile. List: `assets/materials/CATALOG.csv`.

tiles_checker_002, tiles_hex_005, planks_oak_000, planks_painted_011, metal_plates_paintred_005, scifi_panels_orange_004, scifi_panels_white_000, ice_aqua_001, lava_toxic_003, water_caustics_pool_003, sand_beach_000, grass_lush_000

## Skies (`assets/skies/`)

4 skyboxes (six `Sky*.png` faces) with a `lighting.json` of matching Lighting and Atmosphere settings. List: `assets/skies/CATALOG.csv`.

clear_day_azure_000 (lobby), golden_hour_peach_002, night_stars_indigo_001, underwater_tropical_000 (fits Rising Soup)
