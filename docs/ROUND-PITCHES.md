# Round pitches (issue #34)

Mini-game pitches for the rounds after Slip-and-Slide (#15, #16), reviewed by hatimthegoat-ui in PR #35. Each approved round gets split into a `role: backend` issue and a `role: client & content` issue, and every round issue depends on the shared toolkit below.

Cannon Launch and Conveyor Chaos are already listed in [NEXT-STEPS.md](NEXT-STEPS.md), so they aren't repeated here.

## Status

| # | Round | Scope | Status |
|---|---|---|---|
| 1 | Ragdoll Bowling | Medium | **Approved: Week 3** (first themed round). #65 backend, #68 client & content |
| 2 | Rising Soup | Small (once the shove exists) | **Approved: Week 2.** #64 backend, #67 client & content |
| 3 | Slap Court | Medium | **Dropped as a round.** Its charged slap becomes the shared shove (#40, #41). |
| 4 | Hot Potato Ragdoll | Small | **Approved: Week 2.** #63 backend, #66 client & content |
| 5 | Wobbly Waiter | Medium | Later (Week 4+): plate stacking is heavy animation work |
| 6 | Sumo Inflate | Small | **Scaling test: go** (#44), with `Model:ScaleTo` and four conditions (below). Not scheduled yet |
| 7 | Elevator Music Drop | Large | Later (after launch): reuses hazards from other rounds |
| 8 | Pinball Party | Small | Later: reuses the Slip-and-Slide parts (#22) |

Scope means how much of a weekly drop it takes for both roles together: **Small** fits easily, **Medium** fills the week, **Large** needs more than one week.

## Decisions from the review (PR #35)

- **The meme is a skin, not a round.** We keep 4–5 solid round mechanics and swap the theme each week (the bowling ball's face, the soup mascot, the potato's look, music and sounds). A weekly meme drop then costs a model and a sound, not a new round. Each round carries its theme in its definition (#38).
- **Shared toolkit before rounds.** Most pitches assume mechanics nobody owns yet. They're built once, and every round issue depends on them.
- **Slap Court is dropped as a round.** Slap Battles still has 10–40K players online ([RoWatcher](https://rowatcher.com/games/2380077519/slap-battles)), so a slap round invites comparison. The slap lives on as our shove.

## Shared toolkit (Week 2)

| Issue | What | Role | Depends on |
|---|---|---|---|
| #38 | Per-round length and theme in the round definition | backend | #11 |
| #39 | KnockbackService: one server API to push player characters. Server-side `ApplyImpulse` doesn't move a character its player's client owns. This issue alone decides who applies the push; #14 (ragdoll smoothness) keeps it working. **Do #39 before #14**: it unblocks the shove and most rounds. | backend | #12 |
| #40 | Shove, server: remote contract, validation, rate limit | backend | #39 |
| #41 | Shove, client: button, charge, animation, VFX | client & content | #40 |
| #42 | Elimination: shared server state, moving players to the pad | backend | #11 |
| #43 | Spectate camera, eliminated UI, eliminated pad Package | client & content | #42 |
| #44 | One-day test: can ragdoll characters scale up safely? | client & content | #12 |

## What the research says

- **Short rounds and cheap failure drive replays.** Fall Guys rounds last about two minutes, and losing never stings for long because the next try starts in seconds. Controls stay simple (move, jump, dive, grab), so new players join right away.
- **Roblox trends move in about a week**, and players aged 13–24 find games through clips around 30 seconds long. Absurd, heavily edited "brainrot" clips were the biggest clip trend of early 2026. **Every round needs a funny moment that fits in a 10–15 second clip.**
- **Few ragdoll party games compete.** The top ragdoll games are mostly sandboxes (Hyper Realistic Ragdoll, Break a Friend). Ragdoll Royale is the closest party game.
- **HANDOFF §1.8 applies to every pitch:** original assets only. No copyrighted audio, real people or brand names.

Sources: [Pro Game Guides](https://progameguides.com/roblox/top-5-ragdoll-physics-games-on-roblox/) · [Bloxodes](https://bloxodes.com/lists/top-trending-roblox-physics-sim-games) · [Dataconomy](https://dataconomy.com/2026/01/23/from-meme-factory-to-social-petri-dish-the-cultural-life-cycle-of-roblox-trends/) · [Rolearn](https://rolearn.dev/trend-reports/roblox-youtube-tiktok-content-trends-2026) · [GamesRadar](https://gamesradar.com/fall-guys-review) · [Spokesman-Review](https://spokesman.com/stories/2020/aug/13/game-on-fall-guys-and-the-unique-power-of-replay-v)

## The pitches

### 1. Ragdoll Bowling: Strike or Strike Out (Medium)
- **Meme hook:** the players are the pins. A giant bowling ball with an original googly-eyed face rolls in, and everyone flies in slow motion. A "STRIKE" banner over one survivor wobbling makes a 10-second clip.
- **Core loop (60s):** survive 6 waves of balls. Each wave is faster and has more balls, and the last 2 waves curve. A player knocked off the lane is out. Survivors score.
- **Ragdoll hook:** a ball hit applies a big impulse and ragdolls you. Ragdolled bodies roll into other players and take them down too.
- **Backend:** wave spawner and timing, hit detection and impulse on the server, elimination and scoring.
- **Client & content:** lane arena, ball model as a Group Package, strike banner, slow-motion camera, sound.

### 2. Rising Soup (Small)
- **Meme hook:** a giant bowl of soup slowly floods the arena, with an original noodle mascot. The best clips show players flinging each other off the last crouton.
- **Core loop (60–90s):** the soup rises every 10 seconds. Floating platforms sink while someone stands on them. The last players standing win, and touching the soup knocks you out.
- **Ragdoll hook:** a shove near an edge ragdolls the target. Sinking platforms tilt, so ragdolled bodies slide off.
- **Backend:** rising-level state machine, touch-to-eliminate checked on the server, platform sinking, scoring.
- **Client & content:** bowl arena, soup material and steam VFX, splash and "you got souped" screen, sound.

### 3. Slap Court (Medium): dropped as a round, see the decisions above
- **Meme hook:** a 1v1 slap bracket where the loser flies across the room, over an original orchestral sting. Slap games already work well on Roblox, and this is the most clippable pitch.
- **Core loop (60s):** players are paired on small pedestals. Hold to charge a slap and release to hit. Knock your opponent off to win. Winners get re-paired, so the bracket moves fast.
- **Ragdoll hook:** knockback scales with charge time. A perfectly timed counter-slap sends the attacker's force back at them.
- **Backend:** pairing and bracket, server checks on slap range and cooldown (anti-exploit: rate-limit the remote and cap charge time on the server), knockback.
- **Client & content:** charge meter UI, mobile hold-to-charge button, slap animation, impact VFX and sound.
- **Contract first:** needs a new slap-request remote in `Remotes.luau`. Both roles agree on it before work starts.

### 4. Hot Potato Ragdoll (Small)
- **Meme hook:** a potato with an original panicking face, and music that speeds up. When it blows, the holder launches sky-high. Last-0.1-second passes make great clips.
- **Core loop (about 2 minutes, capped):** a random player holds the potato and passes it to someone nearby. When the hidden fuse runs out, the holder explodes and is eliminated. The fuse shrinks each cycle, from about 25 s down to 10 s, so 8 players finish in about 2 minutes. With 2 players, an explosion scores a point instead of eliminating, best of 3.
- **Ragdoll hook:** a pass knocks the receiver back a little. The explosion fully ragdolls and flings the holder.
- **Backend:** holder state on the server, pass validation with a short no-pass-back cooldown, hidden random timer. A pass is a server distance check, not `Touched` (touches between two players' characters are unreliable). Shrinking fuse (about 25 s to 10 s) and a hard cap of about 2 minutes on the round. With 2 players, explosions score points (best of 3) instead of eliminating. A second potato only kicks in when the player count is too high for one potato to finish inside the cap (about 9 or more players; depends on server size, not set yet).
- **Client & content:** potato model, "YOU HAVE IT" HUD, music that speeds up, explosion VFX and sound.

### 5. Wobbly Waiter (Medium)
- **Meme hook:** carry a tall stack of plates across a slippery restaurant while others knock you around. Plates scatter everywhere, with original chef reactions.
- **Core loop (90s):** take plates from the kitchen to the tables. Getting ragdolled drops your whole stack. Most plates delivered wins. Oil puddles appear as the round goes on.
- **Ragdoll hook:** a bigger stack makes you slower and easier to knock over. Anyone can pick up dropped plates, so carrying more is a gamble.
- **Backend:** plate counts on the server, pickup and delivery validation, dropping the stack on ragdoll, scoring.
- **Client & content:** restaurant arena, stacked-plate visuals on the character, oil-puddle hazard as a Package, HUD counter.

### 6. Sumo Inflate (Small)
- **Meme hook:** every few seconds everyone puffs up bigger, until a few giant balloon people bounce around a tiny ring. It's funny with no text at all.
- **Core loop (60s):** sumo, where leaving the ring knocks you out. Everyone grows every 10 seconds and the ring shrinks. The last player in the ring wins.
- **Ragdoll hook:** bump knockback scales with the size difference. Players can deflate to dodge, at the cost of size.
- **Backend:** size steps set by the server from a fixed list (clients never request a size), collision knockback rules, ring-out detection, ring shrink.
- **Client & content:** ring arena, inflate animation and squeak sound, VFX for each size tier.
- **Scaling test (#44): go.** `Model:ScaleTo` on the server grew an upgraded R15 from 1x to 3x while walking and jumping with no broken joints, and a 3x ragdoll landed and got up cleanly (3 of 3). Humanoid scale values (`BodyHeightScale` and the rest) were rejected for now: after a 40-stud drop at 3x the ragdoll bounced 17, 56 and 38 studs, and 2 of those 3 runs were well above the 1x control's worst (25.1). That rests on 3 drops, so rerun more before revisiting it. The round must:
  1. Scale only while standing. Scaling a ragdolled body launched it in 3 of 6 runs (up to 61 studs up), so hold the step until the player gets up.
  2. Set `WalkSpeed` and `JumpHeight` back after every `ScaleTo`, which multiplies them (jump height 7.2 → 21.6 at 3x, so every landing hit the 60 studs/s ragdoll threshold). With them reset, landings were 55.5 studs/s at 3x.
  3. Zoom each client's camera with its size (12.5 → 37.5 studs at 3x), or a 3x body fills the screen.
  4. Accept one pop per step: the character lifts by its hip-height change in one frame. In the 2-player check at 150 ms a watcher saw up to 6.8 studs, a bit over the 6-stud bar set before the check. It's still OK for now: it's upward, in the direction the player is growing, happens once per 10 s step, and never snaps back. If it looks bad in clips, try smaller, faster steps (#135).

  2-player check (Server & 2 Clients, 150 ms, watcher at 60 fps): one jump per step (biggest 6.8 studs) and no snap-backs while a player was scaled; three 3x ragdolls from 40 studs got up cleanly, with at most 2.2 studs per frame seen by the watcher. Details: vault note "2026-12-02 Sumo Inflate scaling test (I-44)".

  Still to check (#135): a phone, shoves between sizes, whether Sumo should raise `FallSpeedThreshold` for big players (landing at 3x is 55.5 studs/s against 60, little room for a shove or a slope), and whether smaller, faster steps hide the pop.

### 7. Elevator Music Drop (Large, after launch)
- **Meme hook:** a fake-calm elevator with original elevator music, until the floor opens without warning. Survivors ride up to the next hazard. The "ding" means panic.
- **Core loop (90s):** 5 floors, each with a hazard the server picks at random (trapdoors, a swinging mop, slippery tiles, fans). Fewest falls wins.
- **Ragdoll hook:** each hazard ragdolls you in a different way. Falling through a trapdoor dumps you in a heap on the floor below.
- **Backend:** floor and hazard sequencer, hazard timing, fall tracking, scoring.
- **Client & content:** 5 floor layouts, hazard Packages, music, the "ding" sound, camera cuts.
- **Why Large:** it's 5 mini-arenas in one round. It works best in week 5 or later, reusing hazard Packages from earlier rounds.

### 8. Pinball Party (Small, added in review)
- **Meme hook:** the players are the pinballs, bouncing around a tilted table between bumpers and flippers. Every bounce is a ragdoll moment.
- **Core loop (60s):** score by hitting targets and bumpers. Falling down the drain loses points or knocks you out.
- **Ragdoll hook:** bumpers and flippers launch ragdolled bodies into each other.
- **Backend:** target scoring, drain detection, round rules on top of the toolkit.
- **Client & content:** the table arena, reusing the bumper balls, conveyor surfaces and motor-hinge sweepers (as flippers) from the Slip-and-Slide arena (#22). Almost no new art or code.

## Plan

- **Week 2:** the shared toolkit (#38–#44) first, then **Hot Potato** and **Rising Soup**. Both are Small once the toolkit exists.
- **Week 3:** **Ragdoll Bowling** as the first themed round. It's the most original pitch, adds no new player input and suits our ragdoll identity.
- **Later:** Sumo Inflate (#44 is a go), Wobbly Waiter, Pinball Party, Elevator Music Drop.

## Round issues

Approved by both roles in PR #35. Each round has one backend issue and one client & content issue. The backend issue defines the arena and replication contract, so the client & content work (arena, models, sounds) can start before it merges.

| Round | Week | Backend | Depends on | Client & content | Depends on |
|---|---|---|---|---|---|
| Hot Potato | 2 | #63 | #38, #39, #42 | #66 | #63, #46 |
| Rising Soup | 2 | #64 | #38, #42 (fun playtest needs the shove, #40 and #41) | #67 | #64, #46 |
| Ragdoll Bowling | 3 | #65 | #38, #39, #42 | #68 | #65, #46 |
