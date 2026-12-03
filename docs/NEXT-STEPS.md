# Ragdoll Meme Party: Next Steps

**Date:** 25 November 2026
**Target:** A public first version (MVP) in **3–4 weeks** with 2 people (roles in [HANDOFF §2](../HANDOFF.md#2-who-owns-what)).

> The tasks below are tracked as GitHub issues (milestones Week 0–4). The issues are the to-do list; this file is the overview.

---

## Week 0: Connect everything (1–2 days)

### Already done
- [x] Tools installed on this computer: Git, GitHub CLI, VS Code, Rokit.
- [x] The project scaffold works (Rojo 7.7.1, Wally, Selene, StyLua are pinned), and its build passes.
- [x] Local Git repo created with LFS, `.gitignore`, CI, README and CONTRIBUTING.

### Ownership rule

**The owner (team lead) creates, hosts and controls every shared account and resource.** Developers are invited in with only the access their work needs. If a developer leaves, nothing leaves with them.

| Owner (team lead) | Developers (including you) |
|---|---|
| Creates and owns the GitHub repo, Roblox Group, Test and Live games, Discord server, TikTok/Shorts accounts, API keys and Ads Manager | Accept invites, write code on branches, open pull requests, build in Team Create |
| Holds **Admin** on GitHub and the **Owner** rank in the Roblox Group | **Write** on GitHub, a **Developer** role in the Group (edit the Test game only) |
| Publishes to **Live**, sets prices, manages payouts | Never publishes to Live, never creates shared accounts under their own name |

### Things to connect

| # | Connect | Created and owned by | Developers do | Why |
|---|---|---|---|---|
| 1 | **GitHub repo** | **Owner** ([GITHUB-SETUP.md](GITHUB-SETUP.md) Part A) | Accept the invite. One developer uploads the starter code (Part B) | Code history, branches, reviews, CI |
| 2 | **Roblox Group** | **Owner** (#4): roblox.com → Communities (formerly Groups) → Create. Roles: Owner, Lead Dev, Developer, Artist, Tester | Join the Group, get assigned a role | The game and its money belong to the Group the owner controls |
| 3 | **Experiences under the Group** | **Owner**: in Studio, open a new Baseplate → **File → Publish As → Create new experience**, Creator = the Group. Make **three** (#8, done): `RMP – Test`, `RMP – Live` and `RMP – CI` (CI uploads only) | Nothing | Never test on the live game |
| 4 | **Team Create + permissions** | **Owner**: turns on Collaborate in the Test place, gives the **Developer** role edit access to **Test only** | Open the Test place from the Group's games in Studio | Developers can build and test but can't break the live game |
| 5 | **Roblox age check** | Everyone, on their own account | Settings → Account Info → verify age | Required since Oct 2026 to collaborate in Studio |
| 6 | **2-Step Verification** | Everyone, on their own account | Turn it on for Roblox and GitHub | A stolen account with edit access can wreck the game |
| 7 | **Rojo plugin in Studio** | Nothing shared | `rojo plugin install`, then Plugins → Rojo → Connect | Live sync from VS Code into Studio |
| 8 | **Discord server** | **Owner** creates it and is server owner. Channels: `#general`, `#dev`, `#art`, `#meme-ideas`, `#bugs`, `#github` | Join through the owner's invite | Team chat and the weekly meme pipeline |
| 9 | **GitHub → Discord webhook** | **Owner** (GITHUB-SETUP A4) | Nothing | Everyone sees PRs and merges |
| 10 | **Issue board** | **Owner**: labels (`Order`, `P0`–`P3`, role), milestones and the Task form ([ISSUES.md](ISSUES.md)) | Pick issues with your role label | One shared task list |
| 11 | **TikTok + YouTube Shorts accounts** | **Owner** creates them and keeps the logins. Can give the marketing person access | Send clips to the owner or marketing | The game's brand stays with the owner |
| 12 | **Group revenue split** | **Owner** sets up Group payouts | Agree on percentages **in writing** before launch | Avoids fights later |

### Also in Week 0 (owner)
- **Open Cloud API key for tests** (#10) (Creator Hub → Open Cloud → API Keys), created by the **owner**. It's limited to a separate **`RMP – CI`** place that only CI uses, and saved by the owner as a GitHub Secret. See [CI.md](CI.md), "Owner setup". **Never let CI publish to `RMP – Test` or `RMP – Live`:** `rojo build` makes a place with only scripts, so publishing it would replace the Team Create map.
### Connect later (week 3+), all done by the owner
- **Roblox Ads Manager:** the owner's account, for paid promotion after launch.
- **Analytics:** developers add custom events in code through AnalyticsService (round started, round finished, quit mid-round). The owner reviews the dashboards.

---

## Week 1: Make one round that's fun

**Goal:** one ragdoll round that's funny with **no meme attached**.

| Task | Owner | Done when |
|---|---|---|
| RoundService: server round loop (#11) | Backend | Phases replicate to clients |
| Ragdoll system (BallSocketConstraints, get up after X seconds) (#12) | Client & content | Players ragdoll on hit or fall and recover |
| Round HUD (#13) | Client & content | Phase and countdown on screen |
| Network ownership tuning (#14) | Backend | Smooth in a 2-player local server and on mobile emulation |
| Round 1 logic: "Slip-and-Slide" (#15) | Backend | Finish order and points |
| Round 1 arena: "Slip-and-Slide" (#16) | Client & content | Playable start → finish |
| Record 5 fail clips and post them (#17) | Client & content records, owner posts | Clips posted. **Go/no-go: at least 3× your usual average views** |

## Week 2: The round system
- Lobby → vote (3 options) → round → results → back to lobby (`Config.Round` already has the timings).
- Points, a round leaderboard and a "MVP of the round" ragdoll pose.
- 2 more rounds (e.g. Cannon Launch, Conveyor Chaos).
- Saving data: levels and coins (ProfileStore, or DataStore with session locking).

## Week 3: Monetization, mobile, polish
- Cosmetics: ragdoll emotes, trails, a VIP lobby gamepass, round-skip vote (dev product).
- Mobile UI pass and a low-end device test.
- Sound effects pass. Every fail needs a funny sound.
- First **meme round** (original assets only).
- Fill out the **Maturity & Compliance questionnaire** (expect Minimal–Mild).

## Week 4: Launch
- Closed playtest with 10–20 people, then fix the top 5 issues.
- Icon and 3 thumbnails (A/B test them), a description with keywords.
- Publish `RMP – Live`. Post clips daily all launch week.
- Watch the dashboards for day-1 retention, session length and where players quit.

## After launch: weekly rhythm
- **Monday:** pick this week's meme. Check it's original, safe and legal.
- **Tuesday–Thursday:** build the round.
- **Friday:** release the update, post clips.
- **Month 2:** add a progression layer (levels, unlocks) so players stay once each meme fades.

---

## Team roles

Three roles: **backend** (waleedA13), **client & content** (hatimthegoat-ui) and **front-end design** (shakoifish-dotcom). See the README's "Team roles" section and [HANDOFF §2](../HANDOFF.md#2-who-owns-what).
