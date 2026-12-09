# Release process

Status: proposed. It is not the agreed rule until the dry run on `RMP – Test` is done and both teammates approve it in the PR (see Open items).

How code gets from `main` into `RMP – Test` and then into `RMP – Live`, so what players run is always a known, reviewed commit.

GitHub never talks to Studio. Rojo copies whatever is in the syncing person's `src/` folder (an old `main`, a branch, uncommitted edits) into the open place, and Publish sends whatever that Studio has open. These rules tie every publish to a commit on `main`.

Who does what (HANDOFF §2): only the owner (waleedA13) publishes to `RMP – Live`. Developers can edit `RMP – Test` only. CI never uploads to `RMP – Test` or `RMP – Live` (it uses `RMP – CI`, see [CI.md](CI.md)).

## Release checklist

Only the owner runs this. Do every step in order. Stop at the first one that fails.

1. **Start from a clean, current `main`.** From the repo root:
   ```bash
   git switch main
   git pull --ff-only
   rokit install
   wally install
   git status
   ```
   `Packages/` is not in Git, so `wally install` makes Rojo sync the packages this commit's `wally.lock` asks for. `git status` must say `nothing to commit, working tree clean`. Note the commit: `git rev-parse --short HEAD`.
2. **CI is green on that exact commit.** Open Actions → CI and find the run for the commit from step 1. All three jobs must pass: "Format, lint, types, build", "Secret and backdoor scan" and "Unit + integration tests (Roblox)". On `main` a skipped test job is not a pass: it means the Open Cloud secrets are missing (see [CI.md](CI.md)).
3. **Freeze `RMP – Test`.** Post in Discord `#dev`: "Test is frozen for a release: no syncs and no map edits until I say it is done." Publish sends the whole place, map included, so a teammate's half-finished arena would go to Live. Wait for a reply from each teammate who has Test open.
4. **Sync that commit into `RMP – Test`.** Open `RMP – Test` in Studio, then:
   ```bash
   rojo serve
   ```
   In Studio: Plugins → Rojo → **Connect**. Wait for the sync to finish, then **Disconnect**. Rojo syncs scripts only. The map, arenas and lighting already live in the place (HANDOFF §6).
5. **Smoke playtest** `RMP – Test` with the checklist below. One failure stops the release. Fix it in a PR to `main` and start again from step 1.
6. **Publish** `RMP – Test` to `RMP – Live`: File → Publish to Roblox As → pick `RMP – Live`. Do this from the same Studio session, with no edits since the smoke test.
7. **Tag the commit** from step 1 (use its hash, not `HEAD`) and push the tag:
   ```bash
   git tag release-YYYY-MM-DD abc1234
   git push origin release-YYYY-MM-DD
   ```
8. **Record it and lift the freeze.** Add one line at the top of HANDOFF §3, above "Done", in a small PR: `Live: release-YYYY-MM-DD (commit abc1234)`. Replace the previous "Live:" line, and keep the old tag in `git tag` for rollback. Then post in `#dev` that Test is open again.

### Tag names

- Format: `release-YYYY-MM-DD`, using the date of the publish. Example: `release-2026-12-15`.
- A second publish on the same day is `release-2026-12-15-2`, a third `release-2026-12-15-3`.
- Tags are never moved or deleted. A bad release gets a new tag.
- List them oldest first with `git tag --list "release-*" --sort=creatordate`.

## Smoke test

Run it in `RMP – Test` after the sync, with 2 players (Test tab → Clients and Servers → **Start** with 2 Players). The lobby needs 2 players to start for every round, so one player alone only shows "Waiting for players".

1. **Joins clean.** The Output window has no red errors from scripts on join. The HUD shows.
2. **Lobby.** The HUD pill shows "Waiting for players" with one player, then "Lobby" with a countdown once enough have joined.
3. **Voting.** After the lobby timer the pill shows "Vote!" with a countdown.
4. **A round starts.** The pill shows "GO!" and the timer counts down. Players spawn in the round's arena.
5. **Each round that exists.** Play at least one full round of each, one after another. Rounds are picked at random, so keep going until all three have run:
   - Slip-and-Slide: the camera faces down the course, touching a kill zone ragdolls you and sends you back to the start, and the round ends on the timer with "TIME'S UP!" in the pill. Nobody is eliminated.
   - Hot Potato: with 2 players it is best of 3. A potato is dealt about 3 s in and passes by getting close. When it explodes the other player scores a point, nobody is eliminated, and the next potato comes about 3 s later. The round ends with "BEST OF 3!". With 3 or more players the holder lands on the eliminated pad instead (check this when you have a third client).
   - Rising Soup: the soup rises, platforms sink under players, and going under the soup knocks you out to the eliminated pad.
6. **Shove.** Tap or press F (hold to charge) on PC, or the round button on a phone emulator. A hit shows the white flash, burst and "BONK!", and the target gets knocked back.
7. **Ragdoll.** A shoved player ragdolls and gets back up.
8. **Elimination and spectate.** In Rising Soup, a player who goes under sees the "ELIMINATED!" banner. With 2 players the other player is last standing, so the round ends at once with "LAST ONE STANDING!". With 3 or more players the eliminated player gets the spectate camera, and the others keep playing.
9. **Results.** When the round ends, the pill shows why ("TIME'S UP!", "LAST ONE STANDING!" or "BEST OF 3!"). There is no results screen or points display yet.
10. **Back to the lobby.** After Results everyone respawns on the lobby floor, and the next Voting phase starts without a restart.
11. **Leave and rejoin.** One player leaves mid-round. The round carries on, and the player can rejoin during the lobby.

When a new round or system ships, add its check to this list in the same PR.

## Rollback

Use it when `RMP – Live` has a problem and the fix is not ready.

1. Post the freeze in `#dev` (checklist step 3). Find the previous good tag: `git tag --list "release-*" --sort=creatordate`, newest last. The one before the bad release is the target.
2. Check it out and sync it:
   ```bash
   git fetch --tags
   git switch --detach release-YYYY-MM-DD
   rokit install
   wally install
   rojo serve
   ```
   In Studio, with `RMP – Test` open: Plugins → Rojo → **Connect**, wait, **Disconnect**.
3. Run the smoke test above.
4. Publish `RMP – Test` to `RMP – Live` (checklist step 6).
5. Go back with `git switch main`. Do not tag the rollback. In HANDOFF §3 set the line to `Live: release-YYYY-MM-DD (rollback from release-...)`, naming both tags. Post in `#dev` that `RMP – Test` holds `release-YYYY-MM-DD` until the fix ships, so nobody builds on the old scripts by surprise. Teammates syncing `main` back lifts this.
6. Fix the problem in a normal PR to `main`, then release again from the checklist with a new tag.

A rollback restores scripts only. If the bad release changed the map in Studio, undo that by hand or with Team Create history. Data saved under a newer save format may not load under the older code, so check any release that changed saved data before relying on a rollback.

## Syncing into `RMP – Test` during development

`RMP – Test` is shared through Team Create, so a sync changes the scripts for everyone who has it open.

1. **Say so first.** Post in Discord `#dev` before you sync from a branch: who, which branch, why.
2. **Last sync wins.** The next person to sync overwrites yours. If you see a message that someone else is synced, wait or ask.
3. **Sync only committed work.** Rojo also sends uncommitted edits, which nobody else can reproduce. Commit and push first.
4. **Sync `main` back when you are done.** `git switch main`, `git pull --ff-only`, `wally install`, `rojo serve`, Connect, then Disconnect. Post in `#dev` that Test matches `main` again.
5. **Test must match `main` before a release.** The checklist syncs `main` again at step 4, so a stray branch never reaches Live.
6. **Never publish `RMP – Test` to `RMP – Live` outside this checklist.**

### Rojo setup

Both machines need:

- The Rojo plugin: `rojo plugin install` (README, Quick start).
- Tools at the pinned versions: `rokit install` (see [TECH-STACK.md](TECH-STACK.md)), and the packages: `wally install`. `Packages/` is not in Git, so run `wally install` after every switch to a commit with a different `wally.lock`.
- `rojo serve` running from the repo root with `RMP – Test` open, then Plugins → Rojo → **Connect**.

If the plugin shows a version mismatch, run `rojo plugin install` again.

## Open items

- The first dry run on `RMP – Test`, from `main`, stopping before step 6. Post the commit hash and the smoke test result on the issue, and fix any step here that did not match what happened. Ask teammates whether they will honour the freeze in step 3.
- Step 6 (the Publish menu wording) and the Rojo Connect and Disconnect wording are not checked by the dry run. The owner notes any difference at the first real release and fixes this doc.
- The "Smoke test" list covers what the game has today. It has no results screen or points check until those ship.
