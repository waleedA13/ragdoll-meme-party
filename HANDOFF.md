# HANDOFF: read this before starting any work

This is the shared source of truth for **everyone and everything working on this repo**: teammates and any automated tools or assistants acting for them. Read it at the start of every session, follow it, and update it in the same PR as your change.

**Last updated:** 2026-12-02 · **Current phase:** Week 0 (setup) → Week 1 (first ragdoll round)

---

## 1. Hard rules (never break these)

1. **Never push to `main`.** Every change goes through a branch and a pull request. (The first scaffold upload was the only exception.)
2. **Never merge** a PR until **CI is green** and **the other person has approved it**. Merge with a regular merge commit (squash and rebase merging are turned off).
3. **Claim before you start** (see §4). Don't start work that someone else has claimed.
4. **One task = one branch = one PR.** Keep PRs small (under ~400 changed lines).
5. **Stay inside your claimed files.** If you need to change a file in someone else's area, ask in Discord `#dev` first, or keep that change in its own small PR.
6. **Edit scripts in VS Code only.** Rojo overwrites any script edited in Studio.
7. **Never commit secrets** (API keys, `.ROBLOSECURITY` cookies, `.env`). The Open Cloud key lives only in GitHub Secrets, managed by the owner. Local keys go in `.env`: copy [.env.example](.env.example), which lists every name.
8. **Original assets only.** No copyrighted songs or clips, no real people's faces or names, no brand logos.
9. **The server validates everything the client sends.** Never trust RemoteEvent arguments.
10. **Don't change project-wide config** (`default.project.json`, `rokit.toml`, `wally.toml`, `selene.toml`, `stylua.toml`, `.github/`) without saying so in the PR title. Example: `[I-<n>] chore(config): add Promise package`.
11. **Pull both repos before you start and before you push.** In this game repo ([waleedA13/ragdoll-meme-party](https://github.com/waleedA13/ragdoll-meme-party)), branch from an up-to-date `main` (`git pull --ff-only`), and before every push merge the branch your PR targets into yours (`git fetch origin`, then `git merge origin/main`, or the PR below if stacked), fix any conflicts and re-run the checks. Merge, never rebase or force-push. In the vault ([waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault)), `git pull --rebase` its `main` before reading it for an issue; to write back, pull again, add your note, commit and push. Rebase is fine there because the vault has no branches or PRs. (§4)

---

## 2. Who owns what

| Area | Owner / lead | Notes |
|---|---|---|
| GitHub repo, settings, secrets | **waleedA13** (owner, Admin) | Everyone else has Write |
| Roblox Group **Risotto Games** (ID `237084865`), `RMP – Test` / `RMP – Live` / `RMP – CI` | **waleedA13** | Developers can edit **Test only**. Only the owner publishes to Live. `RMP – CI` is for CI uploads only. |
| Discord, TikTok/Shorts, Ads, payouts | **waleedA13** | |
| Code: `src/` | Split by role (below), claimed per task (§4) | |
| Team notes: Obsidian vault [waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault) | Everyone | Design notes, playtest results and research. Read it before starting an issue (§4) and add what you learned. Official state stays in this repo (this file, issues, PRs). |

### Roles

Each issue carries a role label. Take issues with your role's label. To work outside your role, ask in Discord `#dev` first, and that role's owner reviews it. New teammates start with [docs/ONBOARDING.md](docs/ONBOARDING.md).

| | **Backend: waleedA13** (`role: backend`) | **Client & content: hatimthegoat-ui** (`role: client & content`) | **Front-end design: shakoifish-dotcom** (`role: front-end design`) |
|---|---|---|---|
| **Focus** | Server, data, pipeline | How the game plays, sounds and feels on the client | How the game looks and moves: UI, animation, VFX |
| **Code** | `src/server/` (services, rounds, data), server-side logic in `src/shared/` (state machines, scoring, Types, Remotes) | `src/client/` gameplay controllers (input, camera, ragdoll, knockback, spectate), client-facing modules in `src/shared/` (display text) | New UI, VFX and animation modules in `src/client/` (one file each, §5), UI style and layout config in `src/shared/` |
| **Systems** | Round loop, round rules and scoring, data saving, remotes, server validation and anti-exploit, network ownership, monetization receipts, analytics events | Ragdoll feel and game feel, controls and mobile input, camera, sound, wiring HUD and menus to game state | Visual design and UX of the HUD, menus and shop, UI motion, character and reaction animations, VFX, mobile layout and readability |
| **Research** | n/a | Game feel | Animation, visual design, UI/UX patterns and VFX techniques: references and experiments written to the vault |
| **Studio** | n/a | Arenas and maps in `RMP – Test`, lighting, Group Packages | VFX and UI assets, animations published to the Group, inside the arena or folder of their claimed issue |
| **Pipeline and tooling** | CI (`.github/`), `rokit.toml`, `wally.toml`, Rojo projects, tests setup, Open Cloud, Dependabot | n/a | n/a |
| **Accounts and money** | Group, experiences, keys and secrets, publishing to Live, payouts, Discord, socials | Records and edits clips; the owner posts them | n/a |
| **Reviews** | Reviews client & content PRs | Reviews backend and front-end design PRs | Reviews the visual side of client & content PRs (as a second reviewer) |

- **Client-side visuals are shared between hatimthegoat-ui and shakoifish-dotcom.** They agree on design direction together in the vault's `Design/Art Direction.md`. If they disagree, the owner decides.
- **Where the two client roles meet:** the issue's role label decides who owns a PR. Gameplay behaviour (what happens, when, and how it's controlled) is client & content; how it looks and animates is front-end design. When one change needs both, split it into two issues, or the other person reviews the part outside the author's role. Existing client files (`RoundHudController`, `SpectateController` and the other controllers) stay with hatimthegoat-ui; front-end design work on them goes through a front-end design issue and hatimthegoat-ui's review.
- **Shared modules:** `Config.luau`, `Types.luau` and `Remotes.luau` are used by every role. Small edits only, and another role's owner reviews them.
- **Owner-only:** anything labeled `needs: owner` stays with waleedA13, whatever the role.
- **Work already in progress keeps its owner:** #11 (RoundService, PR #20) stays with hatimthegoat-ui even though it's backend. waleedA13 reviews it. Open `role: client & content` issues also stay with hatimthegoat-ui unless the owner relabels them.

---

## 3. Current state

### Done
- [x] Hot Potato round, server side (#63): `HotPotatoRound` (`src/server/rounds/`) with its pure rules in `src/shared/Rounds/HotPotato/HotPotatoRules.luau`. **Not in the game yet:** RoundService runs one round and `init.server.luau` still runs Slip-and-Slide (see Known issues).
  - A random alive player gets the potato 3 s into Playing and at the start of each cycle. A pass is a server distance check every Heartbeat (6 studs root to root, nearest wins, never to someone out or holding the other potato). Every new holder, dealt or passed, keeps it at least 0.5 s, the receiver can't hand it straight back for 2 s, and gets a small push through KnockbackService. A player who stays more than 250 studs sideways or 80 up from the center of where everyone started, for 3 s, counts as in pass range of any holder (behind anyone really in range), so flying or teleporting away can't dodge it.
  - The fuse is hidden: 25, 22, 19 ... down to 10 s, each ±2 s at random. On the bang the holder gets a ragdolling launch (`HotPotato:Explode`, or a plain ragdoll if knockback immunity refuses it), clients get `Remotes.PotatoExploded(userId)`, and 1.5 s later EliminationService moves them to the pad (`"Exploded"`).
  - Best of 3 only when the round starts with exactly 2 players: an explosion scores a point for the other player instead, and the next potato comes 3 s after the bang (1.5 s in bigger rounds), so the exploded player has landed. At the 120 s cap every holder explodes as usual; in bigger rounds everyone still in shares 1st, in best of 3 the higher score wins and a tie plays one sudden-death cycle (10 s ±2). From 9 alive players a cycle deals a second potato.
  - A holder who leaves or is knocked out another way hands the potato to a random alive player with a fresh fuse. A ragdolled holder can still pass. The round ends itself 1.5 s after it's decided through `HotPotatoRound.init({ endRound = ... })` (RoundService's `endRoundEarly` in the game), with the reason `LastStanding`, `BestOfThree` or `TimeUp` (short fixed words, ready for #115).
  - Scores: reverse elimination order with the Slip-and-Slide table (10, 7, 5, then 2); players out in the same server step share the best place open; players who left get 0. Definition: `HotPotato`, 140 s, 2 players, theme `Potato` (worst case, sudden death decides at 135 s and the round ends at 136.5 s).
  - Contract for #66 (all server-set): `RoundState` attributes `PotatoHolderUserId` (0 = nobody), `PotatoHolder2UserId`, `PotatoCycle`, `PotatoSuddenDeath`, removed when the round stops; player attribute `RoundScore` (best-of-3 points); `Remotes.PotatoExploded(userId)`.
  - Changed after the review of PR #117: the out-of-bounds pass above; knockouts are stamped with the server time instead of a step count (a player knocked out another way was ranked one step early); the contract is published only when the rules return events, not every Heartbeat; 3 s best-of-3 gap; 140 s round; the default config is a typed `RoundConfig` local, so a missing key fails the type check.
  - 72 new specs (49 unit + 21 integration + 2 for the definition and remote), 350 in all.
  - Checked in a local Server and Clients session with 3 players (Hot Potato wired into `init.server.luau` for the test only), 5 rounds, logged on the server every Heartbeat:
    - 3 players: dealt exactly 3.00 s into Playing; fuses 23.8 to 26.3 s in cycle 1 and 20.4 to 23.3 s in cycle 2; the holder on the pad 1.5 s after the bang; Results 1.5 s after the deciding bang (the round lasted about 53 s, not 135). Every contract attribute cleared at Results.
    - Forced pass (receiver moved next to the holder on the server): the holder changed in the same server frame, and the receiver's client got the push (25 sideways, 10 up, with the stun).
    - The holder kicked: counted as `"Left"`, and the potato went to the last player with a fresh fuse (25.3 s).
    - 2 players (best of 3): two bangs scored 2-0 for the other player, nobody was eliminated, and the round ended 1.5 s after the second. Each bang reached the holder's client as a 150-up launch (about 60 studs in 0.5 s).
    - Found and fixed: with everyone on the spawn, a just-dealt potato moved on in the next frame, so the random pick didn't count. A dealt holder now keeps it 0.5 s too (spec added; re-checked: 0.52 s and 0.50 s holds).
    - `PotatoExploded` fired with no client listener is queued by Roblox and delivered all at once when a listener connects (3 old bangs arrived together). The client (#66) should connect its listener when it starts.
- [x] Slip-and-Slide course camera (#113): `CourseCameraController` (client) keeps the camera facing down the course while `RoundState.RoundId == "SlipAndSlide"`, `Phase == "Playing"` and the local player's `RoundStatus == "Alive"`. Each frame, just before the default camera (render priority Camera - 1), it eases the camera's yaw about its focus toward the direction from the arena's `SlipStart` part to its `SlipFinish` part; the default camera then reads that look direction back, places the camera and checks it against walls. Pitch, zoom and `CameraSubject` are left alone, so it works while `RagdollController` follows the head, and it does nothing unless the camera is `Custom`, so it never fights `SpectateController`. It waits 1.5 s after the player turns the camera (a touch drag that didn't start on a button or the thumbstick, right-mouse drag or mouse lock, Left or Right arrow held, right stick) and then eases back at a rate of 4 per second (about 98% of the way in 1 s). Results, Lobby and Voting hand the camera back as it is. Pure rules are in `src/shared/Camera/CourseCameraRules.luau`; a new course round adds one line to its `COURSES` table.
  - 18 new specs.
  - On touch this only finishes the job with #126: see Known issues. On PC the default (Classic) camera doesn't turn with the character, so the course camera only matters after the player turns the camera.
- [x] Guided onboarding (#124): the repo's `CLAUDE.md` is one line, `@AGENTS.md`, so Claude Code loads the rules by itself. A second session-start hook, `tools/agent/check-onboarding.sh`, lists what's missing on the machine (tools including Git LFS, the vault clone next to the main clone, so it also works in a git worktree such as `.claude/worktrees/<name>/`, the required core, an ignored `.env`) and points to `/onboard` (`.claude/commands/onboard.md`), which walks through only the unfinished steps of docs/ONBOARDING.md and its checklist. The user-level lines in docs/AGENT-SETUP.md §0 are now optional. Checked on macOS: silent on a finished setup, and with an empty home folder and a bare PATH it listed gh, the toolchain and the three required-core items; from a worktree on a finished setup it found the vault. Checked on Windows 11 in Git Bash in the review of PR #125 (silent on a finished setup, including through the `settings.json` command with a space in the path; lists what's missing with an empty home; reports an unignored `.env`).
- [x] Onboarding guide and a front-end design role (#122): [docs/ONBOARDING.md](docs/ONBOARDING.md) takes a new teammate through accounts, tools, the Obsidian vault and Obsidian Git, the agent's plugins, MCP servers and hook, ending with a verification checklist. Its §1.1 and §1.2 collect the security steps and rules from #5, #6, #9, #10, #45, #46 and #47 (age check, 2-Step Verification and 2FA before any access, secrets only in `.env`, key rules, leak response, least access). Required for everyone: superpowers, roblox-skills and game-superpowers (plus UI UX Pro Max for both client roles and frontend-design for front-end design); plugins without a verdict in the vault's Claude Code Plugins Verified note stay optional until they get one (review of PR #123). It's linked from README, AGENTS.md and docs/AGENT-SETUP.md. shakoifish-dotcom joins as **front-end design** (§2, §7), with the `role: front-end design` label (created; `role: client & content`'s description narrowed to match) in docs/ISSUES.md and the Task form, and owners updated in README, CONTRIBUTING, docs/TECH-STACK.md and docs/NEXT-STEPS.md. The owner's account steps are under "In progress".
- [x] Why a round ended (#115): `ReplicatedStorage.RoundState.EndReason` says why the last round ended: `"TimeUp"` for a timed end, or the reason given to `RoundService:endRoundEarly` (`"LastStanding"` from last standing).
  - Set before `Phase` changes to Results, so a client reacting to `Phase` already has it. Cleared (nil) before `Phase` changes to Playing, so a late joiner never sees the last round's reason. It stays set through the Lobby and Voting in between.
  - `EndReason.sanitize` (`src/shared/Round/EndReason.luau`, pure) lets through only 1 to 20 ASCII letters; anything else (spaces, digits, markup, a non-string, nil) is published as `"Ended"`. `endRoundEarly` sanitizes the reason first thing, so a nil reason from untyped code still ends the round, including from inside `start` (review of PR #116). No player-written text can reach it.
  - Also set when the round ends during its own `start`, errors in `stop` or was skipped for a missing arena (`"TimeUp"`). The lobby timer restarting doesn't touch it.
  - 17 new specs (5 unit + 12 integration), 265 in all.
- [x] Design research in every client-side issue (#119): docs/ISSUES.md has a "Client-side design research block" for `role: client & content` and `role: front-end design` issues that goes in the description (Design research section) and in the Agent prompt before `Rules:`. It covers researching references (small screenshots in the vault's `Assets/refs/`, recordings only in the PR), original assets only, the vault design rules, which outside tools are safe (Studio MCP first, `insert_asset` only for scriptless assets with a licence that allows use and the owner's OK, the one exception to original assets, other tools only with a verdict in the vault's plugin note) and captures in the PR. Added to the open issues #17, #41, #44, #66, #67, #68, #101 and #113. #66 also gained two tasks: confirm the Hot Potato arena with waleedA13, and a holder juggle/panic animation.
- [x] End a round early (#96): `RoundService:endRoundEarly(reason)` moves Playing straight to Results, the same as a timed end (round stopped, `Phase` and `PhaseEndsAt` published, `PhaseChanged` fired once, eliminations reset). The pure step is `RoundStateMachine.endPlaying`.
  - Returns false and does nothing outside Playing, when already ending, or when the round started with fewer than 2 players. Called from the round's own `start`, it waits until `start` returns and Playing has been announced; from `stop` or a handler on the Results `PhaseChanged` it does nothing (a handler on Playing ends the round, like any other call during Playing).
  - Who calls it: a round's `RoundSetup` can pass `onLastStanding = EliminationService.onLastStanding`, and RoundService registers a callback that ends the round (after the reset, before `start`, so a round can register its own over it). Slip-and-Slide doesn't eliminate anyone, so `init.server.luau` doesn't pass it yet; the elimination rounds (#63 to #65) add it when they're wired in.
  - 15 new specs (248 in all with #78 and #16).
- [x] Slip-and-Slide arena in `RMP – Test` (#16): `tools/arenas/build-slip-and-slide.luau` was run there unchanged and saved (place version 9; version 11 after the playtest, arena only, no scripts). `Workspace.Arenas.SlipAndSlide` has 26 parts with `SlipStart` (StartPad), `SlipFinish` (FinishLine), `KillZone` (OutOfBounds), `SlipGate` (StartGate) and `ServerOwned` (SweeperBar1 and 2). It sits beside the eliminated pad without touching it.
  - **Run length: 20 to 30 s, not 60 to 90 s.** The round is 45 s (`durationSeconds = 45` in `RoundDefinitions.luau`) instead of the 75 s default, so fast finishers wait less (decision in §7). #16's "Done when" was changed to match.
  - Server and 2 Clients in `RMP – Test` with the game code synced by Rojo, 3 rounds: idle runs took 29.3, 16.4, 27.7, 25.6 and 27.0 s. Playing lasted 45.0 s. The gate opened at GO and closed again at Results. Finishes were recorded in the order players touched the line. A player thrown over the rail at 6 s was ragdolled and back at the start by 7.9 s, then finished. Finished players stopped against the pool's end wall and were never sent back. Both sweeper bars stayed server-owned and spun at their motor speeds (1.60 and 2.00 rad/s).
  - Players start facing down the course with the first bumpers in view, without touching the camera (vault: Design for a Fixed Camera).
  - Phone emulator (Samsung Galaxy A06, 705x338 viewport, window in front): frame time p50 16.9 ms, p95 18.1 ms. SweeperBar1 turned a steady 1.53° per frame (max 1.85°), so no jitter. This is the emulator on a PC; a real low-end phone is still to check (#17).
  - Screenshots are in a PR #112 comment.
- [x] README daily workflow pulls with `--ff-only` (#106): README.md "Daily workflow" now runs `git pull --ff-only` on `main`, like §1 rule 11, §4 and AGENTS.md. A grep for `git pull` without `--rebase` or `--ff-only` finds only the `--allow-unrelated-histories` troubleshooting line in docs/GITHUB-SETUP.md, which is meant to stay.
- [x] HUD waiting state (#78): while the lobby waits for more players, the round HUD shows "Waiting for players" and the player count ("1/2") instead of a countdown that restarts.
  - `RoundText.waiting()` and `RoundText.players(count, minPlayers)` (pure, whole numbers, never below 0) give the text.
  - `RoundHudController` redraws on `Phase`, `WaitingForPlayers` and `MinPlayers` changes, and on `PlayerAdded` and `PlayerRemoving` while waiting, so it never polls the player list. Without `MinPlayers` it shows "Waiting for players" with no count. Same pill, font and colours as #13.
  - 4 new specs (unit). Play Solo: "Waiting for players" and "1/2" across a lobby timer restart. Server and Clients, 2nd client added mid-lobby: Player1's HUD went to "Lobby" and the countdown about 20 ms after the join, then "Vote!" and "GO!" on time. iPhone 7 preset (666x374): the top line fits at about 34 px, inside the safe area.
- [x] Spectate camera, eliminated UI and the eliminated pad (#43):
  - `SpectateController` (`src/client/controllers/`) reads `Player.RoundStatus`, `RoundState.Phase` and `RoundState.AliveCount` (no remotes, no server changes). Pure rules in `src/shared/Spectate/SpectateRules.luau`.
  - Once the local player is out: a red-orange "ELIMINATED!" banner for 2 s, then the spectate camera. It starts on an overview that frames every alive player from above, then cycles through alive players (Q/E, gamepad L1/R1, two big on-screen arrows). A ragdolled player is followed by the head. The bar shows the name and "N left".
  - A late joiner during Playing gets the same camera with "Spectating" and no banner. The normal camera comes back when `RoundStatus` clears (Results).
  - `tools/arenas/build-eliminated-pad.luau` (re)builds `Workspace.Arenas.Shared.EliminatedPad`: the floor is the BasePart EliminationService needs, with 16-stud glass walls on every edge (a jump from the floor got over the first 7-stud walls, and one from another player's head reaches about 13.8 studs), rails, stripes and an "OUT!" sign as children, sized for `Players.MaxPlayers` (24 x 68 in `RMP – Test`, which allows 60). Built in `RMP – Test` beside where the Slip-and-Slide course goes, facing it, and published as a Group Package owned by Risotto Games (asset 110628898436017, version 1). After rerunning the builder, convert the new pad to that package again: right-click the pad in the 3D view (the Explorer's right-click menu didn't open for automated input).
  - 15 new specs. Checked in a local Server and Clients session with 3 players: a real late joiner, Q/E and L1/R1 cycling, the watched player eliminated (back to the overview), the watched player ragdolled (head) and leaving, and round end (all three cameras back on their own characters). Phone check on the iPhone XR simulator: banner, then the bar clear of the thumbstick, jump button and HUD pill. Details in the PR.
- [x] Lobby waiting state (#77): the server tells clients when the lobby is waiting for more players.
  - `ReplicatedStorage.RoundState.WaitingForPlayers` is `true` while the phase is Lobby and there are fewer than `MinPlayers` players, and `false` otherwise. RoundService recomputes it every step from the live player count, so it flips the moment someone joins or leaves, not when the lobby timer runs out. It's only written when the value changes.
  - `ReplicatedStorage.RoundState.MinPlayers` is `Config.Round.MinPlayers`, set once when the server starts, so the HUD can show "1/2" without reading server config.
  - No remote and no change to `RoundStateMachine`. The HUD shows it since #78.
  - 5 new specs (integration). Studio check, Server and 2 Clients: `true` with 0 and 1 player, `false` in the frame the 2nd joined (9.5 s, with the lobby timer still running), then `false` through Voting, Playing, Results and the next Lobby. Play Solo: stays `true` across a lobby timer restart.
- [x] Per-round length and theme (#38): each round sets its own Playing length and its meme theme.
  - `Types.RoundDefinition` is `{ id, displayName, durationSeconds?, minPlayers, theme }`, and `Types.RoundTheme` is `{ id, displayName, propModelId?, musicId?, sfxIds? }` (Group-owned asset ids, `sfxIds` maps a sound's name to its id).
  - Every round's definition lives in `src/shared/Round/RoundDefinitions.luau`, matched to the round module by `id` = the round's `name`. A weekly meme is a new theme there, not a new round. Slip-and-Slide has the `Classic` theme, needs 1 player (the race works solo; the lobby still waits for `Config.Round.MinPlayers`) and lasts 45 s (#16).
  - `RoundDefinition` (`src/shared/Round/`) is pure: `validate` (duration 15 to 300 s or unset, `minPlayers` a whole number of at least 1, non-empty ids, positive whole asset ids), `loadAll` (first id wins, later duplicates are problems) and `durationOf` (the round's length or `Config.Round.RoundSeconds`).
  - `RoundService` loads the definitions when it's created. A bad one errors in Studio and is skipped with a warning in live. Playing lasts the active round's `durationSeconds`, or `Config.Round.RoundSeconds` without one.
  - Clients read `ReplicatedStorage.RoundState` attributes `RoundId` (the active round's `name`) and `ThemeId` (nil without a definition). They're set when the server starts, so late joiners get them too.
  - Every entry, theme and `sfxIds` table is frozen, not just the list (review of PR #95).
  - 28 new specs (20 unit + 8 integration).
- [x] Obsidian check (#107): an agent hook runs `tools/agent/check-obsidian.sh` at session start and on every prompt. With Obsidian open it does nothing; with it closed it opens it and tells the person, or asks them to open it if it can't. macOS uses `pgrep` and `open`. Windows (Git Bash or WSL) uses `tasklist` and PowerShell (install path, then the `obsidian://` link), with Git Bash path conversion turned off and the project path converted by `cygpath`. Tested for real on macOS (Obsidian open) and on Windows 11 in Git Bash by hatimthegoat-ui in the review of PR #108 (open: silent; closed: opened through the install path in about 1 s; a project path with a space works). If Obsidian isn't installed, the hook says so at once instead of waiting 10 s, and on Windows it opens nothing, so no "find an app" dialog. Still untested on a real machine: the `obsidian://` fallback and the failed-launch message (both checked with stand-in commands). The rule is in AGENTS.md, §4 and docs/AGENT-SETUP.md §0.
- [x] CI checks `tools/` and runs weekly (#104): StyLua and Selene now cover the Studio scripts in `tools/` (arena builders), in CI and in every check command. CI also runs on `main` every Monday 06:17 UTC and can be started by hand, so an expired `rmp-ci` key or a Roblox engine change shows up before a PR hits it. Details in [docs/CI.md](docs/CI.md).
- [x] Vault pull wording (#102): AGENTS.md and the user-level instruction line in docs/AGENT-SETUP.md §0 now say `git pull --rebase` for the vault, like §1 rule 11 and §4. **Each teammate updates their own user-level instructions file** with the new line from docs/AGENT-SETUP.md §0.
- [x] Shove, server side (#40): players shove each other, and the server decides who gets hit.
  - Contract in `src/shared/Remotes.luau`: the client fires `Shove(chargeSeconds)` and nothing else. The server fires `ShoveFx(shoverUserId, target: Model?, charge)` to every client for effects. `target` is the character hit (player or NPC) and nil for a whiff, and `charge` is the charge the server used.
  - `ShoveRules` (`src/shared/Shove/`) is pure: charge clamp (0 to `Config.Shove.MaxCharge`, junk and NaN dropped), cooldown, a 5 per second request limit, strength from charge, and the target pick (nearest living character within `Range` and inside the cone, measured on flat ground from server positions).
  - `ShoveService` (`src/server/services/`) checks in this order: rate limit, payload, shove turned off, shover eliminated (`RoundStatus`), dead, ragdolled or without a character, cooldown. The charge is capped at the time since the shover's last shove or since Playing began, whichever is later, so a modified client can't send a full charge on every cooldown or on joining. It then pushes through `KnockbackService.apply` with source `"Shove:<userId>"`, so `lastHitBy` gives elimination credit. A full charge also ragdolls.
  - The shove only works during Playing (`ShoveService.onPhaseChanged`, wired to RoundService's `PhaseChanged`). During Playing, rounds call `ShoveService.setEnabled(on)` and `setMultiplier(n)`, and both reset when Playing ends.
  - 41 new specs (19 unit + 21 integration + 1 Remotes). A solo playtest in a local place fired the real remote: 5 junk payloads did nothing, and a 1e9 charge was clamped to 1.5 and launched an NPC about 86 studs. A 2-player check at 150 ms lag (Server & Clients, phone emulator): 9 of 9 shoves hit the right player, taps moved about 13.5 studs and full charges 92 to 110 studs with a ragdoll (details in the PR comment).
- [x] Server owns hazards tagged `ServerOwned` (#93): `ServerOwnedService` (started in `init.server.luau`) calls `SetNetworkOwner(nil)` on the assembly of every part tagged `ServerOwned`: on start, when a part is tagged later, and when a tagged part moves into Workspace. Anchored parts are skipped. The Slip-and-Slide sweeper bars are the first users.
  - Play Solo with the player standing on each bar for 5 s (25 samples): the tagged bar stayed on the server in 25 of 25. A control bar put back on automatic went to the player in 25 of 25. The bar kept spinning at 1.6 rad/s.
  - 2-player local server (review, Server & Clients, both players moved onto and next to each bar every 0.2 s for 8 s): SweeperBar1 and SweeperBar2 were server-owned in 40 of 40 samples each and kept spinning at their motor speed. The control bar put back on automatic went to the players in 40 of 40 (Player1 19, Player2 21). 3 of 3 bar hits still ragdolled the player. Not checked yet: how the bar looks at 150 and 300 ms lag.
  - 6 new integration specs, 180 in total.
- [x] Ragdoll network ownership and get-up (#14):
  - **Bad get-up fixed.** The ragdoll turned off the `Root` joint, the only link between the HumanoidRootPart and the body, so the root part slid away on its own (14 to 27 studs) and the whole body teleported back to it on get-up. The root joint now stays on (`RagdollRules.keepsJoint`: `Root` for R15 and upgraded avatars, `RootJoint` for R6), so the root part rides with the lower torso.
  - **Every limb gets a fixed network owner** while ragdolled: the player for a player, the server for an NPC (`SetNetworkOwner` on each limb assembly). It goes back to automatic on recover. A standing NPC next to a player was owned by that player's client; with the pin, all 15 limbs of the ragdolled NPC were on the server. Players' limbs already stayed on their own client with automatic ownership (0 of about 2,200 per-frame samples were owned by anyone else, with the other player standing next to them), so nothing changes for players.
  - The player's client keeps simulating their own ragdoll and applies knockback (#39); no ownership flips per push.
  - 2-player local server (phone emulator, touch, 666x374), 3 pushes of (0, 60, 80) per run. Before, at 0 ms: a 13 to 15 stud jump at get-up in both views. After: the worst one-frame jump a watcher saw was 6.4 studs at 0 ms (at launch, most likely Studio throttling the background window: the review re-check with the watcher in front saw 0.9) and 1.8 at 150 and 300 ms, with no watcher frame over 3 studs at 150 or 300 ms. Get-up jumps are under 2.5 studs. Numbers in the PR.
  - 6 new specs (2 unit + 4 integration), 105 in total.
- [x] Pull both repos before you start and before you push (#90): the rule and commands are in §1 rule 11, with the steps in §4 and a line in AGENTS.md.
  - Both Agent prompt templates in docs/ISSUES.md now carry it too (#92): the Code template's claim step, a "before every push" rule and its "Before asking for review" step, the Owner template's docs PR step, and the vault steps in both. Issues opened before #92 still have the old prompt; when you run one, follow §1 rule 11 anyway.
- [x] Read the vault first (#83): everyone reads the team's Obsidian vault ([waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault)) before starting an issue and writes back what they learned. The rule is in AGENTS.md, §2, §4, both Agent prompt templates in docs/ISSUES.md, the user-level instruction line in docs/AGENT-SETUP.md §0, README and the PR template's "Vault notes" section. A vault note that disagrees with the repo loses (§4). **Each teammate updates their own user-level instructions file** with the new line from docs/AGENT-SETUP.md §0.
- [x] Player personas (#79): five players in [docs/PERSONAS.md](docs/PERSONAS.md), from a 9-year-old on an iPad with the sound off to a high-spending leaderboard player. The Task issue form has a required **Personas** field and the PR template a **Personas** section and checklist line. The rule is in AGENTS.md, §4 and docs/ISSUES.md.
- [x] Shared elimination (#42): one server API for every round that knocks players out.
  - `EliminationService` (`src/server/services/`): `eliminate(player, reason)`, `isAlive(player)`, `alivePlayers()`, `eliminationOrder()` (first out first, with the reason), `reset(players)` and `onLastStanding(callback)`. The rules are pure in `src/shared/Elimination/EliminationRules.luau`.
  - Eliminated players go to `Workspace.Arenas.Shared.EliminatedPad` (built in #43). Each keeps their own spot, in rows of 4 that alternate either side of the pad's centre. Until the pad exists, a disabled `SpawnLocation` placeholder is made there at runtime, high above the map and sized for `Players.MaxPlayers`, with a warning.
  - Eliminated players control their own characters, so `EliminationService.step` (server Heartbeat) runs `keepOnPad` every 0.25 s: anyone more than 4 studs past the pad's edge, or below it, goes back to their spot. A respawn while out also goes back to that spot.
  - Clients read attributes, no remote: `Player.RoundStatus` (`"Alive"` or `"Eliminated"`, `Types.RoundStatus`; nil when not in the round, including late joiners) and `ReplicatedStorage.RoundState.AliveCount`.
  - RoundService calls `reset(players)` just before a round's `start` and `reset({})` just after its `stop`, so `stop` can still read the order (`RoundSetup.resetEliminations`). `Players.PlayerRemoving` calls `playerLeft`.
  - `onLastStanding` is called once per round, deferred, when 1 or 0 players are left, so several eliminations in one frame give one call. It's also checked on `reset`, so a round that starts with 0 or 1 players gets it too (in a solo playtest that's every round). Ending the round early is still the round's choice. An error in `resetEliminations` is only warned about, like `start` and `stop`.
  - Rounds must check `isAlive` before letting a player act or score. The shove (#40) already skips eliminated shovers through `RoundStatus`. A round that moves respawned players itself (like Slip-and-Slide) must skip players who are out, or its `CharacterAdded` handler races the pad move.
  - 28 new specs (7 unit + 19 integration + 2 RoundService). The 2-player local server check is in the PR's review comment.
- [x] [Roblox project briefing](docs/BRIEFING.md) covers reference takeaways, market evidence, and pre-flight checks. Consult it before changing the core loop, onboarding, monetization, or architecture (#73).
- [x] Repo created and starter project pushed (`4cc88a3`). CI is green (StyLua, Selene, Rojo build).
- [x] Toolchain pinned in `rokit.toml`: Rojo 7.7.1, Wally 0.3.2, Selene 0.32.0, StyLua 2.6.0, wally-package-types 1.7.0, luau-lsp 1.70.1, jest-roblox 0.4.12, Gitleaks 8.30.1. The full stack is in [docs/TECH-STACK.md](docs/TECH-STACK.md) (#27).
- [x] Repo set to merge commits only (the merge commit is titled with the PR title), with branches auto-deleted after merge (#29). Until #29 it was squash-merge only.
- [x] CI pipeline (`fe57866`, PR #2): StyLua, Selene, luau-lsp strict types and Rojo build, plus Gitleaks and a backdoor scan, in parallel. Then Jest tests in Roblox through Open Cloud. Details in [docs/CI.md](docs/CI.md).
- [x] `RoundStateMachine` (`src/shared/Round/`) implemented test-first. 8 unit tests pass with `jest-roblox`.
- [x] `RoundService` (#11): the server round loop.
  - Clients read `ReplicatedStorage.RoundState` attributes: `Phase` and `PhaseEndsAt` (server time, so compare with `workspace:GetServerTimeNow()`), plus `WaitingForPlayers` and `MinPlayers` (#77), `RoundId` and `ThemeId` (#38), and `EndReason` (#115).
  - Server systems listen to `rounds.PhaseChanged.Event`.
  - 5 integration specs. A 2-player Studio test cycled Lobby → Voting → Playing → Results → Lobby on time.
- [x] Round HUD (#13):
  - `RoundText` (pure) gives the labels "Lobby", "Vote!", "GO!", "Results" and an `m:ss` countdown that rounds up and never goes negative.
  - `RoundHudController` builds the UI in code: a top-centre pill inside the device safe area, with `ResetOnSpawn = false`.
  - Checked on desktop and on the smallest Studio phone (iPhone 7).
  - **UI style starts here:** FredokaOne font (set with `FontFace`, not the legacy `Font`), white text with a dark stroke, yellow countdown, dark rounded pill (`UICorner`).
- [x] Team roles (#25): waleedA13 = backend (server, data, pipeline), hatimthegoat-ui = client & content (client, UI, game feel, Studio, art, audio, clips). See §2.
- [x] Roblox Group created (#4): **Risotto Games**, ID `237084865`, owned by Sheikh_Adnan (waleedA13's Roblox account), Manual Approval. Roles: Owner (built in), Lead Dev (rank 200), Developer (150), Artist (140), Tester (100). The new roles have no permissions yet; access is granted per experience in #9. Unblocks #8 and #45.
- [x] Three private experiences created under Risotto Games (#8). Creator Hub no longer has a Create button, so each was published from a new Studio baseplate (File → Publish As → Create new experience, Creator = Risotto Games). All three have audience "Playtesters" (not public).

  | Experience | Universe ID | Start place ID | Team Create |
  |---|---|---|---|
  | `RMP – Test` | `10779141541` | `96130256240396` | On |
  | `RMP – Live` | `10779141701` | `102970483774955` | Off |
  | `RMP – CI` | `10779141786` | `93816088738909` | Off |

  Unblocks #10, and with #5 done also #9.
- [x] Age check and 2-Step Verification for everyone (#5): waleedA13 and hatimthegoat-ui both finished the Roblox age check, Roblox 2-Step Verification (authenticator app) and GitHub 2FA on 2026-11-26. Unblocks #9 (Team Create access to `RMP – Test`).
- [x] Team access to `RMP – Test` (#9), set up on 2026-11-26:
  - hatimthegoat-ui (Roblox `hatim7676`) is in Risotto Games with the **Developer** role.
  - On `RMP – Test` the Developer role has **Edit experience**. Roblox adds Playtest and Manage webhooks with it, and they can't be turned off separately. Publish, monetization, secrets, analytics and data stores stay off.
  - On `RMP – Live` and `RMP – CI` the Developer role has no permissions at all.
  - `Workspace.Arenas` (an empty Folder) exists in `RMP – Test` (Team Create save, place version 5). Arenas go in `Workspace.Arenas.<RoundName>` (§6).
  - hatimthegoat-ui confirmed they can edit `RMP – Test` in Team Create.

  Unblocks #16 (Slip-and-Slide arena) and the Studio part of #46.
- [x] CI runs the tests in Roblox (#10), set up on 2026-11-26:
  - Open Cloud **User** API key `rmp-ci`, owned by waleedA13's Roblox account. Only `RMP – CI`, scopes `universe-places:write` and `universe.place.luau-execution-session:write`, no IP limit (GitHub runners change IPs). Expires 2027-02-24, or after 60 days unused. Rotate it before then. docs/CI.md has the steps and how to check a key's scopes without a CI run.
  - GitHub: secret `ROBLOX_OPEN_CLOUD_API_KEY` (set by the owner), variables `ROBLOX_CI_UNIVERSE_ID` and `ROBLOX_CI_PLACE_ID`.
  - `test.project.json` turns on `ServerScriptService.LoadStringEnabled`, because Jest needs it in a cloud server. `default.project.json` doesn't, so the game never gets it.
  - The `test` job now fails the PR when a spec fails. Docs-only PRs still skip it.

  Unblocks #52.
- [x] PR test runs no longer cancel each other (#58). The `test` job had one concurrency group shared by every PR, and GitHub keeps only one waiting job per group, so a third PR pushed at the same time cancelled the waiting one. The job now has no group of its own: PRs test in parallel, and jest-roblox waits out Roblox's 429 when the 5 task starts per minute are used up. Pushes to `main` also get one run each, so merges close together no longer drop a `main` run.
- [x] Teammates can create group API keys (#45), set up on 2026-11-26:
  - Roblox's new roles screen has one switch for this, **Manage API keys** (Roles → Creation → API). The separate "Create" and "Administer all" group key switches no longer exist.
  - **Developer** and **Artist** have Manage API keys on (the 2026-11-26 group audit log shows only that addition).
  - **Manage development items** is now on for the **Developer** role (2026-11-27). The first group upload in #46 failed with `PERMISSION_DENIED` without it; after the owner enabled it, the test Decal uploaded successfully.
  - Key rules are in §7.

  Unblocks the asset-upload step of #46.
- [x] Issue board set up (#24): `Order 1`–`Order 5` and `P0`–`P3` labels, Week 0–4 milestones, a Task issue form, and an agent prompt in every issue. Every issue and PR title starts with `[I-<issue number>]`. See [docs/ISSUES.md](docs/ISSUES.md).
- [x] Ragdoll system (#12):
  - `RagdollRules` is pure logic.
  - `RagdollService` (server) swaps Motor6Ds for BallSocketConstraints and ragdolls hard landings. Rounds call `RagdollService.ragdoll(character)`.
  - `RagdollController` (client) sets the Humanoid state and the camera.
  - Ragdoll state goes server → client through the `Ragdolled` character attribute, so no RemoteEvents are used.
  - Tuning lives in `Config.Ragdoll`.
  - 22 specs (10 unit + 12 integration). A hit on someone already ragdolled restarts their recover time.
- [x] Slip-and-Slide round logic (#15):
  - `Types.Round` is the shape every round follows: `{ name, start(arena, players), stop() -> RoundResults }`. `RoundResults` holds `finishOrder` and `points`.
  - `Scoring` (`src/shared/Round/`) is pure: 1st 10, 2nd 7, 3rd 5, other finishers 2, did not finish 0.
  - `SlipAndSlide` (`src/server/rounds/`) uses the parts tagged `SlipStart`, `SlipFinish`, `KillZone` and `SlipGate` inside `Workspace.Arenas.SlipAndSlide`.
    - Players spawn side by side above the start part. The gate opens while the round runs and goes back to how it was when it stops.
    - Finishing counts once per player. A kill zone ragdolls the player and sends them back to the start.
    - A player who respawns during the round (reset, died, loaded late) is sent back to the start after Workspace parenting and spawn placement. Pending respawns are ignored if the round stops or the character is replaced. Touches from anyone not in the round are ignored.
  - `RoundService` starts the round when Playing begins and stops it when Results begins. `rounds:getLastResults()` returns the last results. A missing arena skips the round, and an error in `start` or `stop` is only warned about, so the phases keep moving.
  - 20 new specs (5 unit + 11 SlipAndSlide + 4 RoundService integration). Respawn specs reproduce CharacterAdded before parenting and lobby spawn placement; a real reset still needs a Studio re-check.
- [x] Knockback (#39): one server API pushes any character.
  - Rounds, hazards and the shove call `KnockbackService.apply(character, impulse, source?, { ragdoll?, multiplier? })`. Only server code calls it. The client never sends a push.
  - `impulse` is a velocity change in studs/s, so every avatar flies the same distance. It's clamped to `Config.Knockback.MaxImpulse` (200), and a character ignores new hits for `Config.Knockback.ImmunitySeconds` (0.5 s) after one.
  - NPCs are pushed on the server, which first takes their physics back from any nearby client. Players get the server's velocity change through the `Knockback` remote, and `KnockbackController` applies it to their own character, unless they've respawned since (decision in §7).
  - A push without `ragdoll` turns the Humanoid's steering off (`PlatformStand`) for `Config.Knockback.StunSeconds` (0.5 s), or a standing character barely moves (decision in §7).
  - `src/shared/Remotes.luau` now defines every remote (the server creates them at startup in `init.server.luau`, clients wait). New remotes go there.
  - `KnockbackService.lastHitBy(character)` gives the last `source`, for elimination credit (#42).
  - 39 new specs (24 unit + 15 integration), including the first client spec (`tests/unit/client/`). 2-player playtest at 0, 150 and 300 ms lag and a phone-emulator check: results in PR #62.
- [x] Team Discord server (#6), set up on 2026-11-26:
  - Server **Risotto Games** (ID `1575767406549278740`), owned by waleedA13's Discord account. Text channels `#general`, `#dev`, `#art`, `#meme-ideas`, `#bugs`, `#github`.
  - `#github` has a webhook named **GitHub**. The repo webhook (Settings → Webhooks) posts to it through Discord's `/github` endpoint, as `application/json`, for **Pushes, Pull requests and Issues** only. Issue and PR comments don't post.
  - The webhook URL is a secret. Only the owner keeps it; it's never pasted into the repo, an issue, a PR or an agent chat. If it leaks, delete the webhook in Discord, make a new one and update the repo webhook.
  - hatimthegoat-ui was invited by the owner.

  No issue depends on #6. The `#dev` channel that §1 rule 5 and §2 point to now exists.
- [x] Round selection (#34, PRs #35 and #69): Hot Potato and Rising Soup for Week 2, Ragdoll Bowling for Week 3, with a backend and a client & content issue each (#63 to #68). Scoring rules for timeouts and ties are in #63 and #64. Details in [docs/ROUND-PITCHES.md](docs/ROUND-PITCHES.md).
- [x] **Agent and key setup (#46, PR #53):** [docs/AGENT-SETUP.md](docs/AGENT-SETUP.md) · `.env.example` #47. (#45, group API keys, is done.)
  - Done: GitHub, toolchain and Studio MCP checked on a local Baseplate (Explorer, test Part, playtest, Output; `jest-roblox` 34/34). `tools/assets/check-key.sh` and `upload.sh` read `.env` themselves and keep the key out of command lines and output. hatimthegoat-ui's group key checks out (assets read + write only, expires 2027-02-25).
  - Uploads: the first try got `PERMISSION_DENIED ... unauthorized to create an Decal asset as Group` until the Developer role got **Manage development items**. After that a test Decal uploaded end to end (asset 71753781195242, group-owned, name with `"`, `;` and `\` stored exactly).
  - `RMP – Test` (2026-11-27, Team Create): the agent read the Explorer, created and deleted a Part named `AgentCheck`, ran a playtest with a server line (1 player, place 96130256240396), read the Output and stopped it. In Studio, the Risotto Games experiences list shows only `RMP – Test`, not `RMP – Live` or `RMP – CI`. Both test Decals are archived.
  - Note for the owner: the `RMP – Test` place itself is still named "Sheikh_Adnan's Place: 11262026_1" (the experience is named correctly).
  - **#44 is unblocked** (#12 and #46 are both done): `status: blocked` comes off it when this merges. #41 still waits on #40, and #43 on #42.

### In progress / up next
The issues are the to-do list. This section only summarizes them.

- [ ] **New teammate shakoifish-dotcom (front-end design):** role in §2, setup in [docs/ONBOARDING.md](docs/ONBOARDING.md). First, shakoifish-dotcom does the security setup in ONBOARDING §1.1 (Roblox age check, Roblox 2-Step Verification, GitHub 2FA, Discord 2FA, same as #5) and comments "done" on #122. Then the owner adds them to Risotto Games as **Developer** (the role with Edit on `RMP – Test`, Manage API keys and Manage development items; Artist has only Manage API keys), and invites them to Discord. They then run the ONBOARDING checklist.

- [ ] **Week 0 – Setup (owner):**
  - Order 1: revenue split #7 (Discord #6 is done)
- [ ] **Docs in review:** team roles #25 (PR #26) · tech stack #27 (PR #28) · merge commits #29
- [ ] **Rounds after Slip-and-Slide (all blocked by the toolkit):** picked in #34, see [docs/ROUND-PITCHES.md](docs/ROUND-PITCHES.md).
  - Week 2: Hot Potato (backend #63 in review, client & content #66) · Rising Soup (backend #64, client & content #67)
  - Week 3: Ragdoll Bowling (backend #65, client & content #68)
  - Later: Sumo Inflate (after the #44 test), Wobbly Waiter, Pinball Party, Elevator Music Drop
- [ ] **Week 2 – Shared toolkit (all blocked for now):**
  - backend: per-round length and theme #38 (done) · KnockbackService #39 (done) · shove server #40 (done) · elimination #42 (in review)
  - client & content: shove client #41 · spectate and eliminated pad #43 (in review) · Sumo scaling test #44
- [ ] **Week 1 – First round:**
  - Order 1: RoundService #11 (done, #20) · ragdoll system #12 (done, #19)
  - Order 2: round HUD #13 (done in PR #21) · Slip-and-Slide logic #15 (done in PR #75)
  - Order 4: Slip-and-Slide arena #16 (done, PR #112)
    - `tools/arenas/build-slip-and-slide.luau` (re)builds `Workspace.Arenas.SlipAndSlide` from Studio's command bar.
    - Tags for #15: `SlipStart` (StartPad), `SlipFinish` (FinishLine), `KillZone` (OutOfBounds), `SlipGate` (StartGate, opened at round start and restored at stop). The sweeper bars are tagged `ServerOwned`, so the server simulates them (`ServerOwnedService`, #93). The model's `KillBelowY` attribute is the top of the kill zone.
  - Order 5: fail clips and go/no-go #17
- [ ] **Labels (#36):** `status: blocked` added to #8, #9, #10, #13–#17 and the toolkit issues #38–#44. Rule for keeping labels up to date in §4.
- [ ] **Agent prompts (#71):** every Agent prompt starts by reading `AGENTS.md` and `HANDOFF.md` (rule and owner template in docs/ISSUES.md). Open issues #6 and #7 were fixed on GitHub.

### Known issues
- **The Results screen doesn't show `EndReason` yet** (#115). The server publishes it, but no client reads it. Showing "LAST ONE STANDING!" is client & content work, in its own issue.
- **Touch players still get the Follow camera on the slide.** Roblox's default touch camera (Follow) turns with the character, and it reverts any yaw a script adds: Follow mode's `ClassicCamera` compares its own last output with the current look direction and adds the difference back as rotation, so only changes under its dead zone (about 0.4 degrees a frame at 60 fps) stick. That's true whether the course camera (#113) turns the camera before or after the default camera, so after a big bumper hit the camera stays off the course until the character turns. On the Galaxy A06 emulator the camera was more than 30 degrees off the course for 49% of the run without the course camera, 18% with it, and 0% (after the first 0.6 s) with the course camera plus `Player.DevTouchCameraMode = Classic`. Only the server can set that property (a client gets "lacking capability RobloxScript"): #126 (backend).
- **The course camera also turns a shift-locked character.** In shift lock or first person, turning the camera turns the character, and a held thumbstick curves with the camera. Fine for a slide so far; revisit if a course round needs steering.
- **The course camera only knows Slip-and-Slide.** Another course round needs its own line in `CourseCameraRules`'s `COURSES` (arena name, start tag, finish tag). It faces the straight line from start to finish, so a course that bends would need waypoints.
- **Players stay in the pool through the Lobby.** Nobody is sent back to the lobby spawn after Results, so players wait in the pool until the next round's `start` moves them.
- **Slip-and-Slide doesn't end when everyone finishes.** Finishers wait out the rest of the 45 s round. #96 only ends rounds on last standing.
- **Finishes trust the client's physics.** A player's own device moves their character, so an exploiter could teleport to the finish. Points aren't shown or saved yet; add a server check (minimum time or a checkpoint) before they are.
- **The pad Package in `RMP – Test` still has 7-stud walls.** Version 1 was built before the walls went to 16 studs. Rerun `tools/arenas/build-eliminated-pad.luau` there and publish it as a new version of the package (asset 110628898436017). Until then the 0.25 s server check is what keeps players on it.
- **Places without the real pad get the placeholder.** Local test places and CI have no `EliminatedPad`, so EliminationService makes the floating placeholder, which has no walls. Insert the pad Package (asset 110628898436017) or run `tools/arenas/build-eliminated-pad.luau` there.
- **The ELIMINATED banner has no reason.** Clients only get `RoundStatus`, not the reason (`"Fell"` and so on). Showing it needs the server to replicate the reason, for example a `RoundStatusReason` attribute (backend, #98).
- **The overview has nothing to frame when nobody is alive,** so it holds its last view until Results. Rounds that end on last-standing (#96) make this rare.
- **Only the shove and Hot Potato check elimination so far.** The shove (#40) skips a shover whose `RoundStatus` is `"Eliminated"`, and Hot Potato (#63) reads `EliminationService.isAlive` every step. Slip-and-Slide doesn't eliminate anyone, and the other elimination rounds (#64, #65) must call `EliminationService.isAlive` before letting a player act or score.
- **Hot Potato isn't in the game yet.** RoundService runs a single round, and `init.server.luau` runs Slip-and-Slide. Running Hot Potato needs round selection (voting) so both can be wired: pass `round = HotPotatoRound`, `getArena` returning `workspace` (it needs no arena), and call `HotPotatoRound.init({ endRound = function(reason) rounds:endRoundEarly(reason) end })`. When voting picks it, RoundService must re-read its definition (135 s).
- **Hot Potato passes use positions from the players' own clients,** like the shove: a cheater can teleport next to someone to pass. Dodging by going far away or high up is covered (out of bounds for 3 s counts as in pass range, review of PR #117), but hovering just inside 250 studs still makes the holder chase. Same fix as the finish check (a server-side movement check).
- **`jest-roblox <spec file>` doesn't work** (jest-roblox 0.4.12): it fails with "No project contains the requested file(s)". Run the whole suite with `jest-roblox` instead. It takes about a minute.
- **Ragdoll feel is still open.** Solo and 2-player playtests pass: hard landings ragdoll, small drops don't, players get up after about 3 s, and other players see it. Whether `FallSpeedThreshold = 60` and `RecoverSeconds = 3` *feel* fun still needs a person to judge.
- **`ServerOwned` doesn't follow later changes to a part.** It pins when a part is tagged or moves into Workspace. If a tagged part starts anchored and is unanchored later, or a weld joins or splits its assembly, the new assembly goes back to automatic. Re-tag it (or extend `ServerOwnedService`) if a round does that.
- **Ragdoll smoothness is checked in Studio only.** In the PR #82 review re-check (watcher window in front), a watcher's worst frame was 0.9 studs at 0 ms and 1.2 at 150 ms; at 300 ms one run had a single 4.6-stud frame and the other stayed under 1.1. The 6-stud launch jump from the first #14 run didn't come back, so it was most likely Studio throttling the background window. Still to check: a real phone on mobile data (before #17) and a full server ragdolling at once.
- **Studio throttles background test windows** to about 13 fps, which fakes big jumps (25 to 28 studs) in that window. When measuring what a player or watcher sees, put that window in front.
- **A cheating client can ignore knockback.** The owning client applies the push, so a modified client can skip it. It can already move its own character freely, so taking network ownership wouldn't stop this. A server-side check (expected velocity after a push) can come with anti-exploit work.
- **The shover's position and facing come from their own client.** A cheater can turn or teleport next to anyone within 7 studs and then shove, so within that range they effectively pick their target. Same root as the finish check above; a server-side movement check can come with the anti-exploit work.
- **A stranger can still shove the same player again and again during a round** (persona Meg). The shove is off outside Playing, but there's no per-target limit yet.
- **The shove has no line-of-sight check.** It can reach a player through a thin wall within 7 studs. Add a server raycast if an arena needs walls between players.
- **The shover sees their hit land late.** In the 2-player check at 150 ms lag, the target moved about 0.5 s after the shove and the shover saw it about 1.0 to 1.5 s after (part of that is Studio's 15 fps throttle). The client (#41) should play the swing on press. The shover also sees the usual watcher catch-up (3.5 to 6 studs for 1 to 3 frames after launch), the same as knockback.
- **`RoundDefinition.minPlayers` isn't used yet.** The lobby still waits for `Config.Round.MinPlayers`. Round voting should skip rounds that need more players than the server has.
- **The HUD's player count comes from the client's player list,** not the server. When the 2nd player joins, the HUD can show "2/2" for a frame before the server's `WaitingForPlayers = false` arrives. If that ever looks wrong, publish the server's count on `RoundState` too.
- **The waiting text is words only** (persona Zoey, can't read yet). "1/2" helps, but a wordless cue (an icon of players) would fit #101.
- **`MinPlayers` on `RoundState` is the config value.** If the lobby ever waits for a round's own `minPlayers` (#38), RoundService has to update this attribute too, or the HUD's "1/2" will be wrong.
- **`RoundId` and `ThemeId` are set once, when the server starts.** There's only one round now. When voting picks the round, RoundService must re-read the definition and update both attributes (and the Playing length) before Playing begins.
- **Rounds and the shove check elimination through `Player.RoundStatus`.** The shove reads the attribute (§7). Elimination rounds must check it, or `EliminationService.isAlive` once #42 merges, before letting a player act or score.

Full roadmap: [docs/NEXT-STEPS.md](docs/NEXT-STEPS.md).

---

## 4. How to claim work (prevents conflicts)

**GitHub is the source of truth for who's doing what, not this file.** This file only holds stable context, so it rarely gets merge conflicts.

1. Pick an issue from the current milestone with **your role label** (§2): the **lowest `Order`** whose "Depends on" issues are closed, then the **highest priority** (`P0` first). Assign it to yourself. To add a new task, use the **Task** issue form ([docs/ISSUES.md](docs/ISSUES.md)).
   - Working with the agent: paste the issue's **Agent prompt** into its session. The prompt covers claiming, test-first, checks, the HANDOFF update and the review request.
   - **Read the vault before you start** (see "Read the vault first" below).
2. Create the branch from an up-to-date `main`:
   ```powershell
   git switch main
   git pull --ff-only
   git switch -c feat/<short-name>
   ```
3. **Open a draft PR right away**, even with no code yet, and link the issue:
   ```powershell
   git commit --allow-empty -m "chore: start <task>"
   git push -u origin feat/<short-name>
   gh pr create --draft --title "[I-<issue>] <type>: <summary>" --body "Closes #<issue>"
   ```
   Your claim is now visible to everyone. **Right after opening the PR, update the issue's labels** (see "Keeping labels up to date" below).
4. Before starting, **check open PRs** (`gh pr list`). If another open PR touches the same files, coordinate first.
5. **Before every push**, and again before marking it ready for review, update from the branch your PR targets in this repo (ragdoll-meme-party's `main`, or the PR below if stacked, see "Stacked PRs") and re-run the checks. Fix any merge conflicts locally, never in the PR. Before marking it ready, also update HANDOFF.md (§3, plus §7 for any decision):
   ```powershell
   git fetch origin
   git merge origin/main   # stacked PR: git merge origin/<branch below>
   stylua src tests tools jest.config.luau
   selene src tests tools
   rojo build -o build.rbxl
   jest-roblox
   ```

### Keeping labels up to date
Labels are how everyone picks the next task, so **update them every time you open, mark ready or merge a PR.** Details in [docs/ISSUES.md](docs/ISSUES.md#keeping-labels-up-to-date).
- **After opening a PR:** check the issue's role, `Order`, priority, type and area labels still match the work. Fix them if the scope changed.
- **`status: blocked`:** an open issue with any open issue under "Depends on" carries it. Never start a blocked issue.
- **After a PR merges and closes its issue:** look for issues that list it under "Depends on". If all their dependencies are now closed, remove `status: blocked` from them.
- **New issue:** add `status: blocked` if anything under "Depends on" is still open.

### Stacked PRs (a PR built on another PR's branch)
Use them only when one task really needs another's unmerged code. Say so at the top of the PR ("Stacked on #20"), and merge them bottom-up.
- When the PR below merges, GitHub retargets yours to `main` automatically. Because PRs merge with merge commits, the shared commits are already on `main`, so there's nothing to fix.
- To pick up changes from the PR below (or from `main`), run `git merge origin/<branch>` and push normally. No rebase, no force-push.

### Read the vault first
**Keep Obsidian open while you work.** The vault syncs through the Obsidian Git plugin (pull on start, commit and sync every minute), which runs only while the Obsidian app is open. The repo's agent hook checks this at session start and on every prompt: [tools/agent/check-obsidian.sh](tools/agent/check-obsidian.sh), wired up in `.claude/settings.json`. If Obsidian is closed it opens it in the background; if that fails, the agent asks you to open it before doing anything else. Agents without hook support check by hand (AGENTS.md).

Before starting any issue, `git pull --rebase` your clone of the team vault ([waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault), cloned next to this repo), search it for the issue's topic, read every matching note and follow their `[[links]]` one level out. Say in the PR which notes you read and what they changed (or "none relevant"). When the work is done, write back in this order: `git pull --rebase` the vault, add what you learned (a playtest note in `Playtests/`, a rule in `Design/`, or a line in an existing note), commit, push. A plain `git pull` can stop with "divergent branches" when Obsidian Git has pushed in the meantime; `--rebase` avoids that and is safe in the vault, which has no branches or PRs. This applies to people and agents.
If a vault note disagrees with this file or the issue, the repo wins. Vault notes go straight to `main` without review, so fix the note.

### Player personas
Every issue and PR says which players in [docs/PERSONAS.md](docs/PERSONAS.md) it helps or could hurt (the Task form's **Personas** field and the PR template's **Personas** section). Before marking a PR ready, run the persona checks there: low-end phone, sound off, dead time, griefing, pay-to-win.

### Branch names
`feat/…` new feature · `fix/…` bug · `round/…` a new meme/physics round · `art/…` assets · `docs/…` docs · `chore/…` tooling/config

### Titles and commit messages
- **Every issue and PR title starts with `[I-<issue number>]`.** An issue uses its own number. A PR uses the number of the issue it belongs to: `[I-12] feat: ragdoll system`. No issue yet? Create one first. Details in [docs/ISSUES.md](docs/ISSUES.md).
- Commits: conventional style, `feat: add round voting`, `fix: ragdoll desync on mobile`, `chore(ci): bump checkout`. The merge commit takes the PR title (a repo setting), so `main` carries the `[I-#]` prefix.

---

## 5. Code map and where new things go

Tools, versions and owners: [docs/TECH-STACK.md](docs/TECH-STACK.md). Connecting a coding agent to GitHub, the toolchain and Studio (MCP): [docs/AGENT-SETUP.md](docs/AGENT-SETUP.md).

```
src/server/   → ServerScriptService.Server       (init.server.luau starts services)
src/client/   → StarterPlayerScripts.Client       (init.client.luau starts controllers)
src/shared/   → ReplicatedStorage.Shared          (Config.luau, types, utils)
Packages/     → ReplicatedStorage.Packages        (generated by `wally install`; not committed)
tests/        → ReplicatedStorage.Tests           (test.project.json only; never in the live game)
DevPackages/  → ReplicatedStorage.DevPackages     (Jest; test.project.json only)
tools/        → not synced by Rojo                 (Studio command-bar scripts, e.g. arena builders; never shipped)
```

| Adding… | Put it in | One file per… |
|---|---|---|
| A server system (rounds, ragdoll, data) | `src/server/services/<Name>Service.luau` | service |
| A client system (UI, input, camera) | `src/client/controllers/<Name>Controller.luau` | controller |
| A new round | `src/server/rounds/<RoundName>.luau` (follows `Types.Round`) plus its arena built in Studio at `Workspace.Arenas.<RoundName>` (by hand or with a builder script) | round |
| Shared constants | `src/shared/Config.luau`, or a new `src/shared/<Name>Config.luau` | topic |
| A round's length and theme, or a new weekly meme theme | `src/shared/Round/RoundDefinitions.luau` (`id` matches the round's `name`) | n/a |
| Shared types (`Round`, `RoundResults`, `RoundDefinition`) | `src/shared/Types.luau` | n/a |
| Remotes | `src/shared/Remotes.luau` (one module defines them all) | n/a |
| Pure game logic (no `game:GetService`) | `src/shared/<Area>/<Name>.luau` | module |
| A round's own pure rules | `src/shared/Rounds/<RoundName>/<RoundName>Rules.luau` (Hot Potato is the first) | round |
| A test | `tests/unit/<same path as the code>.spec.luau`, or `tests/integration/<Feature>.spec.luau` | module or feature |
| An arena builder (rebuilds a round's map in Studio) | `tools/arenas/build-<round>.luau` | arena |
| A moving hazard (an unanchored part that hits players) | Tag it `ServerOwned` in the arena builder; `ServerOwnedService` makes the server simulate it | hazard |

**Splitting work this way keeps people out of each other's files:** each round, service and controller is its own file.
- **Shared files with a higher conflict risk:** `Config.luau`, `Remotes.luau`, `Types.luau`. Keep edits there small and merge `main` into your branch often.
- **Pick one way of structuring the code:** plain services and controllers for now. Don't add a framework (Knit, Flamework, etc.) without team agreement recorded in §7.

---

## 6. Studio and Team Create rules

- The **map, arenas and lighting live in the Team Create place** (`RMP – Test`), not in Git.
- **Each round arena is a Model** in `Workspace.Arenas.<RoundName>` (a Model has a PrimaryPart and can be moved with `PivotTo`). Only the person who claimed that round edits it.
- **An arena can be built by a script** in `tools/arenas/build-<round>.luau` (§5). Then the script is the source of truth: a rerun wipes hand edits, so make lasting changes in the script.
- **Reusable models** (props, traps) become Roblox **Packages** owned by the Group once they're used in a second arena.
- **Animations, audio and images** are uploaded **to the Group**, never to a personal account. Otherwise they won't play in the game.
- **Never publish to `RMP – Live`.** Only the owner does that.

---

## 7. Decisions log

Add new decisions at the top. Never edit or delete past entries. Add a new one that replaces an old one instead.

| Date | Decision | Why |
|---|---|---|
| 2026-12-03 | Hot Potato (#63, review of PR #117): a player out of bounds (250 studs sideways or 80 up from the center of the first positions) for 3 s counts as in pass range of any holder, behind anyone really in range. Best of 3 waits 3 s (`BestOf3GapSeconds`) before the next deal, bigger rounds keep 1.5 s. Players out at the same server time share a place (time stamps, not a step count). The round is 140 s. | Refusing far-away players as targets would reward the dodge, so the potato goes to them instead. 3 s outlasts a shove or the launch (peaks near 60 studs), so legit players aren't caught. In best of 3 the exploded player stays in and was dealt the next potato while still in the air. The round removes players and steps the rules with the same time, so time stamps make "same server step" exact. 140 s leaves 3.5 s past the worst-case end for a server hitch. |
| 2026-12-03 | Course camera (#113): during a course round the client eases the default camera's yaw toward the course (start part to finish part), instead of switching to a scripted or Follow camera. It turns the look direction just before the default camera runs (render priority Camera - 1), waits 1.5 s after the player turns the camera, and leaves pitch, zoom and the subject alone. On touch it only fully works once the server sets the Classic touch camera (#126). | Young touch players never turn the camera (vault: Design for a Fixed Camera), and the bumpers left them looking at the rail. Turning only the yaw keeps the default camera's zoom, touch controls and wall checks, works with the ragdoll's head subject, and still lets players who turn the camera look around. Turning before the default camera lets it place the camera and check it against walls (Poppercam); turning after skips that check. |
| 2026-12-03 | The repo gets a `CLAUDE.md` that holds only `@AGENTS.md`, replacing "don't add a tool-specific instructions file" (docs/AGENT-SETUP.md §0). Rules are still written only in AGENTS.md. `.claude/settings.json` gains a second session-start hook (`tools/agent/check-onboarding.sh`) and the repo gets a `/onboard` command, replacing "that settings file holds only this hook" (2026-11-30). (#124) | Claude Code loads `CLAUDE.md` but not `AGENTS.md`, so without it a new teammate's agent knew no rules until they edited their own user-level file. An import adds no second copy of the rules. The check only reads files and installs nothing, so a new person is told what's missing on their first run instead of finding out from a failed step. |
| 2026-12-02 | Every client-side issue (`role: client & content` and `role: front-end design`) includes the design research block from docs/ISSUES.md, in the description and in the Agent prompt (#119). Outside tools (ElevenLabs, Blender, Figma) are used only through official connectors with a verdict in the vault's "Claude Code Plugins Verified" note, and the owner decides on any new one. A Creator Store asset (`insert_asset`) is the one exception to original assets: scriptless, with a licence that allows use, and only with the owner's OK. | The owner asked that all front-end work be researched with screenshots or recordings first and use the best safe tools. One shared block keeps it the same on every issue, and the vault note keeps the security verdicts in one place. |
| 2026-12-02 | A third role, **front-end design** (`role: front-end design`), owned by shakoifish-dotcom: visual design and UX of the HUD, menus and shop, UI motion, animation and VFX, plus research on them. Client & content (hatimthegoat-ui) keeps gameplay on the client (controls, camera, ragdoll and game feel, sound, arenas) and the existing client files. hatimthegoat-ui reviews front-end design PRs; the two agree on visual direction in the vault's Art Direction note, and the owner breaks ties. This narrows the client & content row of 2026-11-25. | A dedicated designer can research and raise the look and feel without waiting on gameplay work. Splitting by "how it plays" and "how it looks", with the issue label as the tiebreaker, keeps the two client roles out of each other's files, and pairing the reviews keeps client visuals consistent. |
| 2026-12-02 | `RoundState.EndReason` (#115) is set by RoundService for every move to Results, not by each round, and stays set until the next Playing starts (not cleared at Lobby). A reason that isn't 1 to 20 letters is published as `"Ended"`, not dropped. | One place covers timed ends, early ends and skipped rounds alike. Keeping it through Lobby and Voting lets a client still show it if Results is short or the player was looking away, and clearing it at Playing is what keeps a late joiner from seeing an old reason. Publishing `"Ended"` still tells clients the round is over, without letting odd text on screen (personas Meg and BigCheese). |
| 2026-12-02 | Hot Potato (#63): every new holder, dealt or passed, keeps the potato at least 0.5 s (`PassCooldownSeconds`) as well as the issue's no-pass-back cooldown (2 s). A ragdolled holder can still pass (only the root position counts). A holder who leaves or is knocked out another way hands it to a random alive player with a fresh fuse in the same cycle. The explosion eliminates 1.5 s after the bang, and the round ends itself 1.5 s after it's decided through an injected `endRound`. The contract attributes are removed when the round stops. | Without the hold, a crowd would bounce the potato every frame (the 3-player Studio check showed a dealt potato moving on one frame later when everyone stood on the spawn), which nobody can follow (persona Zoey) and which rewrites the holder attribute each Heartbeat (persona Kai). A ragdolled holder rolling into someone makes a good clip. A fresh fuse is fair to the new holder, who did nothing wrong. The 1.5 s beat lets everyone see the launch before the pad move and Results. Ending through `endRound` covers the cases last-standing can't: survivors sharing 1st at the cap and a decided best of 3, where nobody is eliminated. |
| 2026-12-02 | Ending a round early (#96): RoundService ends Playing for every round whose setup passes `onLastStanding` (EliminationService's), not each round on its own. It registers the callback after resetting eliminations and before `start`, so a round that needs its own timing (an explosion before Results) registers over it and calls `endRoundEarly` itself. A round that started with fewer than 2 players never ends early. | One place gets the edge cases right (twice, inside `start`, from `stop`, from a `PhaseChanged` handler) instead of three round modules. EliminationService also calls back at the start of a 0 or 1 player round (someone left during Voting); ending then would show Results the moment the round began, so a solo or 2-player server would never play. |
| 2026-12-02 | Slip-and-Slide keeps its 20 to 30 s run, and its round is 45 s (`durationSeconds` in `RoundDefinitions.luau`). This replaces the 60 to 90 s run target in #16. | Five idle runs in `RMP – Test` took 16 to 29 s. A short, fast slide suits clips and young players, and a 90 s run needs about three times the arena (more parts on low-end phones). The round doesn't end when everyone finishes, so with the 75 s default fast finishers waited about 45 s; 45 s still leaves time for a fall and a respawn. |
| 2026-11-28 | Round definitions (#38) live in one shared list, `src/shared/Round/RoundDefinitions.luau`, matched to round modules by `id` = `name`, not inside each round module. RoundService publishes `RoundId` and `ThemeId` as `RoundState` attributes, like `Phase`. A bad definition errors in Studio and is skipped in live (`RunService:IsStudio()`, overridable in specs). | Clients can read the list to theme the HUD and VFX without requiring server code, and the server entry point didn't need to change. Attributes reach late joiners with no remote. Failing loudly in Studio catches a bad drop before it ships; skipping in live keeps the other rounds running. |
| 2026-11-30 | Agents check that the Obsidian app is open at session start and on every prompt, through a project hook in `.claude/settings.json` that runs `tools/agent/check-obsidian.sh` (#107). The hook opens Obsidian if it's closed and never blocks the prompt. That settings file holds only this hook; repo rules stay in AGENTS.md. | The vault only syncs while Obsidian runs, so a closed app leaves notes unpushed and teammates reading stale ones. A hook in the repo reaches every teammate's agent without each person setting it up. Blocking the prompt would lose what was typed, so the hook opens the app or tells the agent to ask instead. |
| 2026-11-30 | Format and lint `tools/` in CI (not type-check), and run CI on `main` weekly (Mondays 06:17 UTC, off the hour so GitHub doesn't delay or drop the run) plus on demand (#104). No automatic deploy to Test or Live yet. | Arena builders are reviewed code that changes often. luau-lsp needs a Rojo sourcemap, which `tools/` doesn't have. The weekly run catches a dead key or an engine change on a quiet week and keeps the key's 60-day unused timer from running out. `rojo build` would still replace the Team Create map, so deploys stay manual until Week 4. |
| 2026-11-29 | `WaitingForPlayers` (#77) is computed in RoundService from the phase and the live player count on every step, not from the state machine's lobby restart, and only written when it changes. | It flips as soon as a 2nd player joins (up to 20 s sooner than the next timer restart), and the state machine stays unchanged. Writing only on change keeps it from replicating every frame (persona Kai, low-end phone). |
| 2026-11-29 | Moving hazards are simulated by the server: tag the part `ServerOwned` and `ServerOwnedService` pins its assembly with `SetNetworkOwner(nil)` (#93). Players' characters stay with their own client. | An unanchored hazard otherwise goes to the nearest player's client, which can stall or speed it up for everyone (exploit, and a desync on a laggy phone), and watchers see it jitter when ownership moves. Play Solo: a tagged bar stayed on the server with the player on it in 25 of 25 samples; an untagged one went to the player in 25 of 25. 2-player local server (review): both bars on the server in 40 of 40 samples each; the untagged control went to the players in 40 of 40. The cost: a player near a bar sees it with their ping. |
| 2026-11-29 | Spectate (#43): the camera starts on an auto-framed overview of all alive players, not on one player, and the overview is one stop in the next/previous cycle. A late joiner during Playing spectates too, with "Spectating" and no banner. The eliminated pad is built by `tools/arenas/build-eliminated-pad.luau`, with players facing the course. | Young players never turn the camera (vault: Design for a Fixed Camera), so the default view has to show the round. Late joiners otherwise stare at the lobby for up to 90 s (persona Zoey), and must not be told they lost (#42 decision). A builder script is repeatable and reviewed like code (#16 decision). |
| 2026-11-29 | Shove (#40, review): the shove only works during Playing, and a round's shove settings reset when Playing ends. `ShoveFx` sends the hit character (Model) instead of a UserId. The charge is capped at the time since the shover's last shove. | Off between rounds closes the lobby griefing case (persona Meg). The reset keeps a round that failed in `stop` from leaving the shove off or scaled. A Model lets clients play the impact on NPCs too, and tell a whiff from a hit. Without the cap, a modified client could launch and ragdoll someone every 0.6 s. |
| 2026-11-28 | Elimination (#42): a player who leaves mid-round counts as eliminated with reason `"Left"`: they stay in the elimination order but are dropped from round results (rounds #63 to #65 score that way). Late joiners have no `RoundStatus` (nil), not `"Eliminated"`. RoundService resets eliminations when a round stops as well as when it starts. Eliminated players are kept on the pad by a server check every 0.25 s, not by a collision group. | Leaving has to lower the alive count so a round can end, and dropping leavers from results stops a rage-quitter outranking a player who was knocked out (review of PR #81). A late joiner was never knocked out, and the spectate UI (#43) shouldn't tell a new player they lost. Clearing at stop keeps the last round's statuses out of the lobby. A collision group that ignores the arena would drop eliminated players through the floor, and one that ignores only alive players means every alive player needs a group too; the check is a few lines, and the real pad gets walls in #43. |
| 2026-11-28 | Shove (#40): the server skips an eliminated shover by reading the `RoundStatus` attribute, not by calling `EliminationService`. A whiff starts the cooldown too. A shove on someone who is still immune from another hit counts as a whiff. A full charge ragdolls. Requests count against the limit before anything else is read. | The attribute is set only by the server, so the check is just as safe, and the shove doesn't wait on the elimination PR (#81). A whiff with no cooldown would make spamming free. One push per target per hit keeps two shovers from stacking a fling. Counting first keeps junk spam cheap. |
| 2026-11-28 | Ragdolls keep the `Root` joint on (`RagdollRules.keepsJoint`), and every limb assembly gets a fixed network owner while ragdolled: the character's player, or the server for an NPC. Ownership goes back to automatic on recover. Players keep simulating their own ragdoll (#14). | Playtest: with `Root` off, the root part slid 14 to 27 studs away from the body and the body teleported back to it on get-up. A standing NPC next to a player was owned by that player's client; pinning keeps a ragdolled NPC's limbs on the server. Players' limbs stayed with them either way, so the pin is a guarantee for them, not a fix. |
| 2026-11-28 | Everyone, person or agent, pulls both repos before starting an issue: the game repo (merge its latest `main` into the branch before every push) and the vault (pull before reading and before pushing notes), fixing conflicts and re-running the checks locally (#90). Merge, never rebase. | Up to four PRs are open at once and several edit AGENTS.md and HANDOFF.md. A branch that falls behind `main` shows conflicts or a red CI run only after the push. Branch protection isn't available on our plan, so rules like this hold by agreement. |
| 2026-11-28 | Everyone, person or agent, reads the team's Obsidian vault before starting an issue, says in the PR which notes they read, and writes what they learned back to the vault. The rule lives in AGENTS.md, HANDOFF §4, the Agent prompt templates and each person's user-level instructions (#83). | The vault holds design direction, playtest results and research, but nothing pointed agents to it. #14 (PR #82) missed two relevant notes: Reaction Animation Set and Quality Standards. |
| 2026-11-27 | Every issue and PR is checked against the five player personas in docs/PERSONAS.md, through a required field in the Task form and a section in the PR template (#79). | Pacing, onboarding, mobile and monetization choices should serve real players. The current loop already has up to ~90 s of waiting for late joiners and ~45 s for fast finishers, which nobody would catch from the code alone. |
| 2026-11-27 | Tag the arena's StartGate with `SlipGate` (#16, PR #22), matching #15's round code. | The round opens and restores gates by tag; an untagged gate leaves players stuck at the start. |
| 2026-11-27 | Arenas can be built by a Studio command-bar script in `tools/arenas/` instead of by hand (#16, PR #22). Each arena is a Model, not a Folder. An obstacle becomes a Group Package only once a second arena reuses it. | A script is repeatable and gets reviewed in a PR like code. A Model has a PrimaryPart and `PivotTo`. Packaging before anything is reused adds work for no gain. |
| 2026-11-27 | Wait for Workspace parenting and a scheduler frame before moving a respawned Slip-and-Slide character (#15). Stop waiting if the round ends, the character changes or five seconds pass. | The reviewer reproduced Roblox overwriting the earlier teleport with lobby spawn placement. The regression fixture now applies that placement after CharacterAdded. |
| 2026-11-27 | Rounds follow `Types.Round` (`name`, `start`, `stop`) and find their parts by CollectionService tag inside their own arena folder, not by part name. Arena builders add the tags. RoundService runs one round for now; it skips the round if its arena is missing and only warns if the round errors (#15). | One small shape lets later rounds plug in the same way. Tags keep the code independent of how the arena is built, and a missing arena or a broken round shouldn't stop the round loop. |
| 2026-11-27 | Enable **Manage development items** for the **Developer** role (#46), following the upload condition in #45. | The first group asset upload failed with `PERMISSION_DENIED` despite an Assets API read + write key. Enabling the permission allowed the test Decal upload to succeed. |
| 2026-11-27 | Knockback without a ragdoll (#39): the pushed Humanoid gets `PlatformStand` for `Config.Knockback.StunSeconds` (0.5 s), on the client for players and on the server for NPCs. Before pushing an NPC, the server takes its physics back (`SetNetworkOwner(nil)` on each assembly), since Roblox otherwise hands it to a nearby player's client. | Playtest, push of (0, 30, 80) studs/s on a standing player: with no stun it moved about 3.4 studs (the Humanoid cancels it), with the 0.5 s stun 40 to 56 studs, the same at 0, 150 and 300 ms lag and on a phone emulator. A ragdolled push goes about 71. An NPC next to a player was owned by that player's client until the server took it back; after that it moved 40 studs. |
| 2026-11-27 | Keep the research and technical briefing in [docs/BRIEFING.md](docs/BRIEFING.md) as a reference for relevant changes (#73). | The briefing records the evidence and proposed playtest targets. The handoff governs repository workflow. |
| 2026-11-27 | Every Agent prompt starts by reading `AGENTS.md` and `HANDOFF.md`, and each person's own agent setup points there too (#46 step 0). | Agents don't load `AGENTS.md` on their own, so the repo rules only reach them when something tells them to read it. |
| 2026-11-26 | Approved rounds after Slip-and-Slide (#34, PR #35): **Hot Potato** and **Rising Soup** in Week 2, **Ragdoll Bowling** in Week 3. Sumo Inflate waits on the scaling test (#44). Wobbly Waiter, Pinball Party and Elevator Music Drop come later. Each round has a backend issue that owns the arena and replication contract, and a client & content issue that builds on it (#63 to #68). | Both roles rated these the most fun and clippable, and they're Small or Medium once the shared toolkit exists. Writing the contract in the backend issue lets the arena and models start before the server code merges. |
| 2026-11-26 | The team Discord server is named **Risotto Games**, after the Roblox Group, not after one game (#6). GitHub posts only Pushes, Pull requests and Issues to `#github`. | One studio server works for future games too, the same reason the Group is a studio. Those three events give PR and issue activity without a message per comment or CI run. |
| 2026-11-26 | Knockback on a player's character (#39): the server computes the velocity change and sends it through the `Knockback` remote; that player's client applies it (`KnockbackController`). The server never takes network ownership to push. NPCs are pushed on the server. #14 builds on this and keeps each player's client simulating their own ragdoll. | 2-player playtest, about 14 pushes per approach at 0, 150 and 300 ms incoming lag: taking ownership snapped the pushed player back a median 4.7, 10.2 and 15.9 studs; the client applying it stayed at 1.1, 0.9 and 1.3 studs. The push landed equally fast both ways. Watchers saw slightly more snap with the client applying it (#14's job). |
| 2026-11-26 | The `test` job has no shared concurrency group; PRs test in parallel (#58). This replaces "one test run at a time across all PRs" (#10). | GitHub keeps only one waiting job per concurrency group and cancels the rest, which looks like a failed check. jest-roblox 0.4.12 already waits out Roblox's 429 (5 task starts per minute per key) and pins each task to its own uploaded place version, so parallel runs are safe. |
| 2026-11-26 | Group API keys (#45): Developer and Artist get **Manage API keys** only; development-item permissions are added later only if an upload needs them. Key rules: each person creates their own key **under the Group**, with **only** the Assets API (read + write); sets an expiry (for example 90 days) and, if possible, limits it to their own IP; names it `<github-name>-assets`; keeps it only on their own machine (password manager or the ignored `.env`), never in the repo, an issue, a PR, Discord or an agent chat; and if a key leaks, revokes it at once and tells the owner. | Group assets can only be uploaded with a key created under the Group, and asset ownership can't change later. Starting from the smallest permission, and keys limited to one API, keeps a leaked key's reach small. |
| 2026-11-26 | `test.project.json` turns on `ServerScriptService.LoadStringEnabled`. `default.project.json` never does (#10). | Jest loads spec files with loadstring, so tests can't run in a cloud server without it. The test place only goes to `RMP – CI`, so the game never gets it. The backdoor scan still blocks `loadstring` in our code. |
| 2026-11-26 | CI uses an Open Cloud **User** API key owned by waleedA13's Roblox account, not a Group key. Only `RMP – CI`, the two write scopes, a 90-day expiry (#10). | Roblox now advises against Group keys. Only the owner can see or manage a User key; a Group key could be managed by any member given API key permission (#45). |
| 2026-11-26 | Team Create is on for `RMP – Test` only. `RMP – Live` and `RMP – CI` have it off (#8). | Nobody builds in Live or CI. Live changes only when the owner publishes, and CI only receives test uploads, so a live editing session there could only get in the way. |
| 2026-11-26 | The Roblox Group is a general studio, **Risotto Games**, not a per-game name. All games, assets and revenue belong to it. New roles start with no permissions; each permission is added only when a task needs it (#9, #45). | Every game shows the Group as its creator, so one studio name works for future games. Starting from zero keeps member management, spending and payouts with the owner only. |
| 2026-11-26 | Add a `status: blocked` label for open issues with an open "Depends on" issue. Labels are updated after every PR is opened and after every merge (§4). | Stale labels make people start work that can't be done yet or miss work that's ready. |
| 2026-11-26 | The weekly meme is a theme (skin) on an existing round, not a new round. Each round definition carries its own length and theme (#38). | A weekly drop then costs a model and a sound, which two people can sustain. |
| 2026-11-26 | Build a shared round toolkit (knockback, shove, elimination/spectate, per-round length) before new rounds. Every round issue depends on it. Slap Court is dropped as a round; its slap becomes the shared shove. | Most rounds need the same mechanics; building them once avoids per-round copies. A slap round would be compared to Slap Battles. |
| 2026-11-26 | Merge PRs with regular merge commits, titled with the PR title. Squash and rebase merging are off. This replaces "Squash-merge only". | Stacked PRs merge cleanly with no rebase or force-push, and the `[I-#]` title still lands on `main`. |
| 2026-11-25 | Ragdoll supports both rig types: Motor6D rigs get ball sockets added; upgraded avatars (AnimationConstraint + built-in BallSocketConstraints) only have their AnimationConstraints turned off. Hard landings use the peak fall speed, not a one-frame drop. | Player characters now ship with the Avatar Joint Upgrade (no Motor6Ds). The server sees landings smoothed over about 4 frames, so a one-frame check missed them |
| 2026-11-25 | When the lobby restarts its timer (too few players), `PhaseEndsAt` moves forward, but `Phase` stays `Lobby` and `PhaseChanged` doesn't fire. | Otherwise the HUD countdown would show a time in the past while waiting for players |
| 2026-11-25 | Two roles: waleedA13 = backend (server, data, networking, security, CI/pipeline, accounts); hatimthegoat-ui = client & content (client, UI, game feel, Studio building, art, audio, clips). Each reviews the other's PRs. | Clear areas mean fewer conflicts, and every PR gets a reviewer who knows the other side. |
| 2026-11-25 | Every issue and PR title starts with `[I-<issue number>]`. A PR uses the number of the issue it belongs to. | Anyone can see which task a PR or a commit on `main` belongs to at a glance. |
| 2026-11-25 | Work is tracked as issues with `Order N` (sequence) and `P0`–`P3` (priority) labels, Week 0–4 milestones, and an agent prompt in each issue. Owner-only work is labeled `needs: owner`. | One shared to-do list. Anyone, person or agent, can pick the next task and run it the same way. |
| 2026-11-25 | Tests: Jest (`roblox/jest`) run by `jest-roblox`: hidden Studio locally, Open Cloud in CI. Write the failing spec first. | One test framework; Lune can't run Jest; test-first keeps `main` green |
| 2026-11-25 | CI uploads only to a separate `RMP – CI` place, with a key scoped to it. Never to Test or Live. | `rojo build` has only scripts and would replace the map; a leaked key can only touch an empty place |
| 2026-11-25 | No Playwright. E2E = manual checklist plus Studio smoke playtests. | Playwright can't drive the Roblox client |
| 2026-11-25 | Gitleaks for secrets; Dependabot for GitHub Actions only; Wally packages pinned and reviewed by hand | GitHub secret scanning is paid on private repos; nothing audits Wally packages |
| 2026-11-25 | Skip GitHub branch protection. Use rules 1–2 in §1 instead. | Private repo on a free plan can't lock `main` |
| 2026-11-25 | waleedA13 owns and hosts all shared accounts. Others are developers with Write / Test-only access. | One accountable owner; nothing is lost if someone leaves |
| 2026-11-25 | Code in Git via Rojo; map in Team Create; models as Packages; source art via Git LFS | Git can't merge place files |
| 2026-11-25 | Rokit + Wally (not Aftman/pesde) | Most widely used and documented |
| 2026-11-25 | Game: **Ragdoll Meme Party** (physics party game, weekly meme rounds) | Fastest MVP (3–4 weeks), most viral, small team |

---

## 8. Updating this file

- Update §3 (state) and §7 (decisions) **in the same PR** as the change they describe.
- Keep it short. Long explanations go in `docs/`.
- If this file and the code disagree, the code is right. Fix this file.
