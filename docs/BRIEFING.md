# Roblox Project Briefing

## Project Context & Inspiration

Use this reference when evaluating changes to Ragdoll Meme Party's core loop, onboarding, monetization, or architecture. Start with [AGENTS.md](../AGENTS.md) and [HANDOFF.md](../HANDOFF.md), and use the existing project design as the baseline. Reference notes are based on sampled playback and on-screen captions. The project applications are implementation choices derived from those observations.

| TikTok reference | Verified content | Project application |
| --- | --- | --- |
| [Patrick: Better 3D models](https://www.tiktok.com/@momentumcash/video/7709035596139744543) | Describes a 3D model workflow with a critic's pass before acceptance. | Review candidate assets in Studio against the reference, gameplay readability, collision, and performance before accepting them. |
| [Patrick: Roblox game ideas](https://www.tiktok.com/@momentumcash/video/7704119464786185502) | Looks at dead games, asks what was fun and why, and suggests reinventing the ideas. | Identify a reusable player action and its appeal. Prototype an original variation and test whether players choose to repeat it. |
| [Oksitaine: Five first-game tips](https://www.tiktok.com/@oksitaine/video/7707440528274640150) | Covers a proven mechanic, a clear promise, the first 10 seconds, thumbnail testing, and the 16+ publishing rule discussed in the clip. | Make the core action available within 10 seconds of player control. Test honest thumbnails and verify current audience eligibility in Creator Hub before release. |

## Market Research & Design Guardrails

Rolimon's sampled CCU as retrieved on 2026-11-27. Compare all-time peaks with recent peaks as a scale check. Use same-weekday baselines and cohort retention to evaluate updates. The snapshots alone cannot establish causation. [Rolimon's methodology](https://www.rolimons.com/gametable) · [RoMonitor Stats cross-check](https://romonitorstats.com/leaderboard/likes/)

| Case | Observed pattern | Design decision |
| --- | --- | --- |
| **Thriving: Brookhaven RP** | 625K seven-day peak vs. 1.30M all-time. Players tell stories with homes, vehicles and friends. Private-server perks give hosts more control. Voldex lists Friday updates. [Roblox](https://www.roblox.com/games/4924922222/Brookhaven-RP) · [Update cadence](https://www.brookhavenrp.com/guides/updates) · [CCU](https://www.rolimons.com/game/4924922222) | **Do** give friends reusable ways to play together between content drops. |
| **Thriving: Adopt Me!** | 801K seven-day peak vs. 1.88M all-time. Pet care earns XP and currency, collections and trades create goals, and Stars reward return visits. Weekly updates mix activities, seasonal content and fixes. Paid examples include an extra pet pen slot and XP boosts. [Release feed](https://www.playadopt.me/news) · [Tasks and paid slot](https://www.playadopt.me/news/active-needs-notes) · [Stars](https://www.playadopt.me/news/new-star-rewards) · [CCU](https://www.rolimons.com/game/920587237) | **Do** tie short activities to visible milestones and test small improvements alongside content. |
| **Declined: Grow a Garden** | 69K seven-day peak vs. 22.38M all-time. Restocks and offline growth create return triggers. The listing still shows events. Players cited inflation, duplication concerns and monetization friction. Those reports are hypotheses about churn. [Roblox](https://www.roblox.com/games/126884695634066/Grow-a-Garden) · [CCU](https://www.rolimons.com/game/126884695634066) · [Player discussion](https://www.reddit.com/r/growagarden/comments/1q9bj4t/22_million_live_players/) | **Do not** balance around event peaks or stack currencies without measuring sources, sinks and first-session confusion. |
| **Declined: Dead Rails** | 33K seven-day peak vs. 1.48M all-time. The co-op train-survival experience still showed a recent update. The public tracker does not establish why demand fell. [CCU and game listing](https://www.rolimons.com/game/116495829188952) | **Do** measure repeat runs and first-run completion before diagnosing the decline or adding more content. |
| **Removed: Pokémon Brick Bronze and Project Pokémon** | Project Pokémon's developer reported a 2018 rights-holder takedown of Pokémon experiences and cited Brick Bronze's earlier shutdown. [Developer statement](https://devforum.roblox.com/t/the-end-of-roblox-pokemon/158872) | **Do not** build around unlicensed brands, characters, music or art. Track asset rights and use assets the experience has permission to load. |

- **Do** ship small, reversible updates at a pace the team can sustain. Give each release an owner, a success metric and a rollback path. Keep platform integrations replaceable and check asset permissions in a published test place. [Roblox audio privacy rollout](https://devforum.roblox.com/t/action-needed-upcoming-changes-to-asset-privacy-for-audio/1701697/4734)
- **Do not** sell competitive power, interrupt the first loop with purchase prompts, or migrate live data without checking older saves. For new offers, default to cosmetics and optional private-server controls.

## Core Loop & Retention Requirements

- **Onboard through play.** Give the player one visible action on spawn, immediate feedback, an earned outcome and a next choice. First prototype target is one completed loop within 60 seconds on touch controls.
- **Make progress legible.** Add one near-term unlock and one longer-term goal to the approved loop. Preserve earned progress across reconnects. Surface how to reach the next milestone.
- **Build repeatable variation.** Use different objectives, hazards or decisions that fit the approved game. Verify the base loop works between events, at low population and without purchases.
- **Give friends a reason to play together.** Put at least one shared goal or replay flow in the first playable slice and provide a way to participate on arrival.
- **Measure outcomes.** Log server-side onboarding steps for first action, first reward and second loop. Review D1/D7 retention and completion by device and release. Compare event-day peaks with post-event return behavior. [Roblox funnel events](https://create.roblox.com/docs/production/analytics/funnel-events) · [Roblox analytics](https://create.roblox.com/docs/production/analytics)

## Technical & Architecture Rules

- **Authority.** Clients send intent and render feedback. The server owns scores, rewards, purchases, inventory and competitive outcomes. Validate type, size, finiteness, ownership, match state, distance and cooldown as applicable. Rate-limit remotes and prompts on the server. Treat client-owned physics as untrusted for scoring. [Client-server security](https://create.roblox.com/docs/scripting/security/client-server-boundary)
- **Persistence.** When player persistence is introduced, use one server-owned data service with session locking so only one server can write a player's profile at a time. Version schemas and test migrations on old profiles. Use budget-aware, bounded retries and non-yielding `UpdateAsync` transforms where writing directly. Stagger autosaves and release sessions on leave and shutdown. Block durable grants when the profile is unavailable. Never save fallback data over a failed load. Deduplicate developer products by `PurchaseId` and acknowledge only after the grant is durable. [Player data and purchasing](https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing)
- **Structure.** Follow the project's sync map and module conventions. Put authoritative Luau services in `ServerScriptService`, server assets in `ServerStorage`, shared types and remote contracts in `ReplicatedStorage`, and presentation/input in client controllers. Use strict types at new module and remote boundaries. Keep content tuning in data and clean up connections, tasks and temporary instances at lifecycle boundaries.
- **Performance.** Initial acceptance targets, pending project baselines, are p95 client frame time at or below 33 ms on a named lower-end phone and p95 server frame time at or below 16.7 ms at intended server capacity. Record device, player count and scenario. Profile peak physics and round transitions with MicroProfiler. Cap active assemblies and effect lifetimes, batch replication, and avoid per-frame world scans. Test streamed clients, simulated latency and memory after repeated rounds. [Roblox performance guide](https://create.roblox.com/docs/performance-optimization/improve)

## Agent Pre-Flight Checklist

1. Read local instructions and handoff. Verify the target place, sync workflow and source of truth before editing.
2. Identify the approved player outcome and acceptance check. Use references to justify specific choices in the existing design.
3. Trace the existing module, event and instance paths. Verify ownership and reuse the established entry point.
4. Check server validation, persistence compatibility, asset permissions and rollout risk for every affected boundary.
5. Identify the required Studio or repository checks and applicable device/server budgets before changing anything.
