# Player personas

Five players to design for. Check every issue and PR against them (see [How to use](#how-to-use) below). They're based on the game as built on 2026-11-27, so update them when the loop changes.

Two numbers from `src/shared/Config.luau` shape most of the friction below:

- **One loop is 113 s:** Lobby 20 + Vote 10 + Round 75 + Results 8. A player who joins mid-round can wait almost 90 s before they get to move.
- **Slip-and-Slide runs finish in 20 to 29 s**, but the round lasts 75 s, so fast finishers stand around for about 45 s.

---

## 1. `zoey_bloxx2015`: the sound-off tablet kid

- **Player profile:** Under 13 (age 9). iPad 7th gen, touch. Sessions of 15 to 25 minutes. F2P; maybe a 400 Robux gift card on her birthday.
- **Play context:** After school at the kitchen table with the sound off. Plays alone, but joins a classmate when she sees them online.
- **What hooks her:** Her avatar flopping off the Slip-and-Slide pool drop, which is funny with no audio. A big "GO!" and a yellow countdown she can follow without reading rules. Coming 3rd and seeing "+5".
- **Quit triggers:** Joining during Playing and having nothing to do for over a minute, with nothing telling her when she gets a turn. Rules that need sound or a paragraph of text (with sound off, she won't notice a Hot Potato tick). Touch buttons that sit where the HUD pill is.
- **Spending and progression:** Free things she can wear: a daily-login hat, a badge to show her friend. If she spends anything, it's one meme emote she saw someone use in the lobby.
- **Discovery and sharing:** The home page "Recommended" row and what her classmates play. Never clips; tells friends about "the game where you fall in the pool".
- **Chat:** `how do i play`

## 2. `TTV_ragdollgremlin`: the clip farmer

- **Player profile:** Teen (15 to 16). PC with OBS or the Windows Game Bar. Sessions of 1 to 3 hours. Occasional spender (Friday allowance).
- **Play context:** Late evenings and weekends with a 3 to 4 person Discord call. Plays to make TikTok and Shorts clips; a session with nothing funny on camera counts as wasted.
- **What hooks them:** A shove that launches a friend across the map (the 200 studs/s clamp already looks huge). A Ragdoll Bowling strike that sends 5 bodies flying. Hot Potato going off on whoever was taunting.
- **Quit triggers:** Watchers see a 4 to 6 stud snap on knockback (#14), so the clip looks laggy even when the hit felt clean. Results and voting push the next funny moment further away. A HUD that crowds the frame and can't be hidden.
- **Spending and progression:** Anything that makes the clip funnier: death sounds, flight trails, a hit effect with a name. A hide-HUD or camera mode keeps them longer than any skin. A server-wide troll item, if everyone sees who bought it.
- **Discovery and sharing:** TikTok and Shorts first, then Roblox search. Invites the whole call. Each posted clip is free acquisition, so this player is the most valuable per hour.
- **Chat (voice):** "Nobody move, I'm recording, do it again, DO IT AGAIN."

## 3. `xX_Kai_Xx`: the server-hopper on a cracked phone (high churn)

- **Player profile:** Teen (13 to 14). A 4-year-old Android with 3 GB RAM, on mobile data. Sessions of 5 to 10 minutes across many games. Strict F2P, no payment method.
- **Play context:** On the bus and in short breaks. Solo. Decides whether a game is worth it in the first 90 seconds.
- **What hooks him:** Landing in a full server mid-chaos, so the game looks popular. A ragdoll before he even understands the round. A round short enough to finish before his stop.
- **Quit triggers:** A server with 2 people (he leaves within 90 s). Frame drops when 10+ ragdolls hit the pool together, then a crash to the home page. A first 30 s of Lobby and Vote countdowns on a 6-inch screen.
- **Spending and progression:** Won't spend. Free daily streaks and a visible level might bring him back. He still matters: he fills servers, and a full server is what hooks Zoey.
- **Discovery and sharing:** "Popular" and "Up and coming", picked by thumbnail and player count. Doesn't share.
- **Chat:** `dead game` (right before leaving)

## 4. `MegsPlaysWithMaya`: the parent who plays with her kid

- **Player profile:** 18+ (mid-30s). Laptop and phone. Sessions of 30 to 45 minutes. Impulse cosmetic buyer: 100 to 300 Robux on something her kid finds funny.
- **Play context:** Weekend afternoons in the same room as her 10-year-old. Picked this game because it has no gore and no "dating" servers.
- **What hooks her:** Rounds short enough for "one more, then dinner". Both of them laughing at the same fail. The kid beating her on the Slip-and-Slide.
- **Quit triggers:** Toxic chat or strangers adding her kid. One stranger shoving them off the map again and again with no way to stop it. Unclear prices, or anything that looks like a loot box.
- **Spending and progression:** A private server at the usual Roblox price, so she controls who plays with her kid. Matching outfits or emotes for two. A one-time starter pack that says exactly what's in it.
- **Discovery and sharing:** Her kid picks the game; she lets it stay because it looks safe. Mentions it to other parents, never clips.
- **Chat:** `gg maya you got me again lol`

## 5. `BigCheese_Bloxian`: the leaderboard whale

- **Player profile:** Teen (16 to 17). PC at home, phone at school. Sessions of 2+ hours, daily. Heavy spender: a parent's card, 1,000 to 5,000 Robux a month on a game he likes.
- **Play context:** After homework, in public servers. Wants to be the best player in the room and own the rarest cosmetic.
- **What hooks him:** Winning a full lobby (10 points for 1st) and climbing a server or weekly board. A title or effect free players can't get. A new round each week to master first.
- **Quit triggers:** Finishing first, then waiting out the 75 s timer. No saved stats, so a win counts for nothing. Exploiters teleporting to the finish (HANDOFF §3 known issue: finishes trust the client's physics), which makes his rank worthless.
- **Spending and progression:** Limited-time cosmetics, a season pass with visible tiers, a winner's crown everyone in the server sees. **Never sell an in-round advantage:** he'd buy it, but the other four personas would leave and his lobbies would empty.
- **Discovery and sharing:** Roblox YouTubers, groups, "Up and coming". Invites friends to beat them. Clips his wins.
- **Chat:** `ez 4th win in a row who wants to 1v1 on slide`

---

## Comparison

| Persona | Device | Main motivation | Biggest churn risk | Best retention lever |
|---|---|---|---|---|
| zoey_bloxx2015 | iPad, touch, sound off | Visual slapstick, short wins | Joins mid-round, ~90 s with nothing to do | Instant play for late joiners, visual-only round cues |
| TTV_ragdollgremlin | PC | Funny clips for TikTok/Shorts | Knockback looks laggy to watchers (#14) | Smooth watcher view, hide-HUD/camera mode, bigger big moments |
| xX_Kai_Xx | Low-end Android | Instant chaos in a full server | Empty server or frame drops, gone in 90 s | Full servers, a mobile performance budget for ragdolls |
| MegsPlaysWithMaya | Laptop + phone | Safe shared laughs with her kid | Toxic chat, griefing strangers | Private servers, clear one-time packs, easy mute/block |
| BigCheese_Bloxian | PC + phone | Status, rank, rare cosmetics | Exploited boards, idle time after finishing | Server-side finish check, saved stats, end rounds early |

Three changes help all five: cut dead time (end a round once everyone has finished or is out, get late joiners in faster), fix the watcher-side knockback snap (#14), and check finishes on the server before any score is shown or saved.

---

## How to use

**Writing an issue:** fill in the **Personas** field of the Task form. Name the personas the work helps, any it could hurt, and the churn risk it touches. "None" is a fine answer for pure tooling, but say why.

**Opening a PR:** fill in the **Personas** section of the PR template the same way, based on what the PR actually does.

**Before calling work done, check:**

- **Kai:** does it still run on a low-end phone? Count parts, ragdolls, effects and remotes per second.
- **Zoey:** can you understand it with the sound off and no reading? Do touch controls stay clear of the HUD?
- **Dead time:** does it add waiting, or remove it?
- **Meg:** can a stranger use it to grief, or does it expose kids to chat?
- **BigCheese:** can a client fake it? Does it sell an advantage?

If a change helps one persona at another's cost, say so in the issue or PR instead of picking one quietly.
