# Round pitches (issue #34)

Seven mini-game pitches for the rounds after Slip-and-Slide (#15, #16). **Nothing here is approved yet.** The reviewer comments on each pitch in the PR, then we mark the approved ones below and split each into a `role: backend` issue and a `role: client & content` issue.

Cannon Launch and Conveyor Chaos are already listed in [NEXT-STEPS.md](NEXT-STEPS.md), so they aren't repeated here.

## Status

| # | Round | Scope | Status |
|---|---|---|---|
| 1 | Ragdoll Bowling | Medium | Pitched |
| 2 | Rising Soup | Small | Pitched |
| 3 | Slap Court | Medium | Pitched |
| 4 | Hot Potato Ragdoll | Small | Pitched |
| 5 | Wobbly Waiter | Medium | Pitched |
| 6 | Sumo Inflate | Small | Pitched |
| 7 | Elevator Music Drop | Large | Pitched |

Scope means how much of a weekly drop it takes for both roles together: **Small** fits easily, **Medium** fills the week, **Large** needs more than one week.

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

### 3. Slap Court (Medium)
- **Meme hook:** a 1v1 slap bracket where the loser flies across the room, over an original orchestral sting. Slap games already work well on Roblox, and this is the most clippable pitch.
- **Core loop (60s):** players are paired on small pedestals. Hold to charge a slap and release to hit. Knock your opponent off to win. Winners get re-paired, so the bracket moves fast.
- **Ragdoll hook:** knockback scales with charge time. A perfectly timed counter-slap sends the attacker's force back at them.
- **Backend:** pairing and bracket, server checks on slap range and cooldown (anti-exploit: rate-limit the remote and cap charge time on the server), knockback.
- **Client & content:** charge meter UI, mobile hold-to-charge button, slap animation, impact VFX and sound.
- **Contract first:** needs a new slap-request remote in `Remotes.luau`. Both roles agree on it before work starts.

### 4. Hot Potato Ragdoll (Small)
- **Meme hook:** a potato with an original panicking face, and music that speeds up. When it blows, the holder launches sky-high. Last-0.1-second passes make great clips.
- **Core loop (3 cycles of about 45s):** a random player holds the potato and passes it by touching someone. When the hidden timer runs out, the holder explodes and is eliminated. The timer gets shorter each cycle.
- **Ragdoll hook:** a pass knocks the receiver back a little. The explosion fully ragdolls and flings the holder.
- **Backend:** holder state on the server, touch-pass validation with a short no-pass-back cooldown, hidden random timer.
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

### 7. Elevator Music Drop (Large, after launch)
- **Meme hook:** a fake-calm elevator with original elevator music, until the floor opens without warning. Survivors ride up to the next hazard. The "ding" means panic.
- **Core loop (90s):** 5 floors, each with a hazard the server picks at random (trapdoors, a swinging mop, slippery tiles, fans). Fewest falls wins.
- **Ragdoll hook:** each hazard ragdolls you in a different way. Falling through a trapdoor dumps you in a heap on the floor below.
- **Backend:** floor and hazard sequencer, hazard timing, fall tracking, scoring.
- **Client & content:** 5 floor layouts, hazard Packages, music, the "ding" sound, camera cuts.
- **Why Large:** it's 5 mini-arenas in one round. It works best in week 5 or later, reusing hazard Packages from earlier rounds.

## Recommendation (for review)

- **Week 2, 2 more rounds:** Hot Potato (#4) and Rising Soup (#2). Both are Small and reuse the ragdoll system (#12).
- **Week 3, first meme round:** Ragdoll Bowling (#1) or Slap Court (#3). Both have the strongest clip moment. Slap Court needs the `Remotes.luau` contract agreed first.

## Questions for the reviewer

1. Which rounds look most fun and most clippable to you?
2. Which ones look too heavy on the client & content side (arena, VFX, animation) for one week?
3. Any arena or asset problems, for example Packages we could reuse across rounds?
4. Anything to cut or change before these become issues?
