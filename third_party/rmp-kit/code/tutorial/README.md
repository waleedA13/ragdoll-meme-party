# Rmp Tutorial

> **Reference only.** This is documentation for a module in the licensed kit (`third_party/LICENSES.md`). It is untested here: none of the kit's code has been run in Studio or in our CI. Nothing in `third_party/` goes into the game as is. To use a piece, open an issue for it, copy only what you need into `src/` with a one-line source comment, adapt it to our Config, Remotes and UI Kit, and write jest-roblox specs first (HANDOFF §1, §5). If anything below disagrees with HANDOFF.md or AGENTS.md, the repo rules win.

A tutorial has one job: get a brand-new player to **enjoy the core loop once, fully, and want the next goal**, as fast as possible. Players who are taught well stay; the aim is never "explain everything". This skill turns that into decisions you can check, a drop-in module, and a rubric.

## Principles that change outcomes

**Teach by doing**
- One verb per step, one goal on screen, one pointer. Two pointers means the player follows neither.
- Show, then let them do it. Objective text is **8 words or fewer** (Rule of thumb), names the control for the current device, and never covers the play area.
- No slideshows. Tips appear **when the situation happens** (first time the backpack fills, first time near a trader), not in a queue at spawn.
- Hints wait. Show extra help only after the player has been stuck for several seconds (6 to 10 s is a sensible start; tune it with data). Progress resets the timer.

**Reward early and often**
- First reward inside the first minute, big and unmistakable (sound, number pop, short celebration). Every step pays something visible, even if small.
- The **whole core loop happens once** in the first session, and ideally several times in the first five minutes.
- If a step asks the player to buy something, guarantee they can afford it (top up to exactly the price).
- Then **reveal depth gradually**: HUD buttons appear as their step begins; locked features are shown with a lock and a price, not hidden.
- The end of the tutorial hands over a **next goal** (a quest, a gate with a price, a goal chain). "Tutorial complete" with nothing next is where players stall.

**Respect players**
- Skippable for returning accounts immediately and for new players after the first step, with a short confirm. A server skip grants what the steps would have paid.
- Resumable: progress is saved per step id on the server; a rejoin continues where they left; finished steps never show again; new steps added later show only to players who lack them.
- No unskippable cutscene longer than a few seconds. No purchase prompts, daily-reward pop-ups or community prompts while onboarding runs.
- Never gate social play behind the tutorial: friends can join, talk and play together from second one.
- Stop guiding once the player shows competence (they did it without the hint): drop the beam, keep the objective.

**Platform and accessibility**
- Control names come from the device the player is using now (touch, gamepad, keyboard), and update when they switch. Read bindings from the Input Action System when the game uses it.
- Prompts sit inside safe areas (`ScreenGui.ScreenInsets`), readable on a small phone, touch targets at least about 44 px.
- Colour plus shape or text for every cue (beam plus outline plus words). Respect `GuiService.ReducedMotionEnabled`: no pulsing, no moving textures. Caption any voiced line.

**Measure and iterate**
- Funnel every step on the server with `AnalyticsService:LogOnboardingFunnelStepEvent(player, step, stepName)`; step 1 is "Joined", the last is "Finished". Use `LogFunnelStepEvent` with a versioned funnel name ("Tutorial_v3") when you reorder steps.
- Log skips and hint displays as custom events (one event name, the step id in a custom field).
- Fix the **largest drop first**, one change at a time, cohorted by join date. A/B small things: hint delay, step order, reward size.
- Targets to start from (Rule of thumb, replace with your own data): each early step keeps **90% or more** of the players who reached it; time to first reward **under 60 s**; tutorial finished by **70% or more** of players who started it; whole tutorial **under 3 minutes**.

## Guidance tools: when to use each

| Tool | Use when | Avoid when |
|---|---|---|
| Beam from feet to target | Target is off-screen or across the map | Target is already in view (clutter) |
| `Highlight` (Occluded) | Interactable in view among many look-alikes | Many targets at once (one per step; Roblox caps active highlights) |
| `ProximityPrompt` hint | The verb is "walk up and press" | The action is a HUD button |
| HUD button pulse or hand | Target is a GUI button | World targets (point in the world instead) |
| Camera nudge | Player must notice something behind them, once | Repeatedly, or for players with Reduced Motion |
| NPC demo / ghost player | Verb is physical (jump timing, combo) | Text would do; never block input while it plays |
| Level design (show, try, test) | Obby, horror, platforming | Economy steps the space cannot show |

## Patterns by genre (first five minutes)

| Genre | Feel of the first 5 minutes | Anti-pattern |
|---|---|---|
| Simulator / tycoon | Collect, sell, upgrade, first pet or dropper inside 2 minutes; number goes up every few seconds | Long walk to the first pad; shop before the first sale |
| Trend / viral | The title verb in the first 30 s (steal, grab, escape); first risk event teaches the rule | Being robbed by a far richer player in minute one; no newcomer grace |
| Obby | Moving within seconds; first checkpoint in under 20 s; the first jumps teach by shape | Text explaining jumping; a hard jump before the first checkpoint |
| Combat | One weak, owned enemy; first kill in under a minute; one ability at a time | Full-strength enemies and five abilities at spawn |
| Horror | Quiet first rooms; the first threat has a long, readable warning and a visible counter | Unfair first death with no lesson; the lesson lives in a wall of text |
| Social / RP | No gate: own a house, car or outfit within 30 s; tips appear as you use features | Forced tutorial before you can join friends |
| Tower defense | First placement in the first wave with a pointer to a good spot; first wave cannot be lost | Explaining every tower and stat before wave 1 |

