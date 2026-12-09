# Release process

How code gets from `main` into `RMP – Test` and then into `RMP – Live`, so what players run is always a known, reviewed commit.

GitHub never talks to Studio. Rojo copies whatever is in the syncing person's `src/` folder (an old `main`, a branch, uncommitted edits) into the open place, and Publish sends whatever that Studio has open. These rules tie every publish to a commit on `main`.

Who does what (HANDOFF §2): only the owner (waleedA13) publishes to `RMP – Live`. Developers can edit `RMP – Test` only. CI never uploads to `RMP – Test` or `RMP – Live` (it uses `RMP – CI`, see [CI.md](CI.md)).

## Release checklist

Only the owner runs this. Do every step in order. Stop at the first one that fails.

1. **Start from a clean, current `main`.** From the repo root:
   ```bash
   git switch main
   git pull --ff-only
   git status
   ```
   `git status` must say `nothing to commit, working tree clean`. Note the commit: `git rev-parse --short HEAD`.
2. **CI is green on that exact commit.** Open Actions → CI and find the run for the commit from step 1. Both `static` and `security` must pass, and `test` must pass or be skipped only because the commit is docs-only. A "Tests skipped" warning about missing secrets is not a pass.
3. **Sync that commit into `RMP – Test`.** Open `RMP – Test` in Studio, then:
   ```bash
   rojo serve
   ```
   In Studio: Plugins → Rojo → **Connect**. Wait for the sync to finish, then **Disconnect**. Rojo syncs scripts only. The map, arenas and lighting already live in the place (HANDOFF §6).
4. **Smoke playtest** `RMP – Test` with the checklist below. One failure stops the release. Fix it in a PR to `main` and start again from step 1.
5. **Publish** `RMP – Test` to `RMP – Live`: File → Publish to Roblox As → pick `RMP – Live`. Do this from the same Studio session, with no edits since the smoke test.
6. **Tag the commit** from step 1 and push the tag:
   ```bash
   git tag release-YYYY-MM-DD
   git push origin release-YYYY-MM-DD
   ```
7. **Record it.** Add one line at the top of HANDOFF §3, above "Done", in a small PR: `Live: release-YYYY-MM-DD (commit abc1234)`. Replace the previous "Live:" line, and keep the old tag in `git tag` for rollback.

### Tag names

- Format: `release-YYYY-MM-DD`, using the date of the publish. Example: `release-2026-12-15`.
- A second publish on the same day is `release-2026-12-15-2`, a third `release-2026-12-15-3`.
- Tags are never moved or deleted. A bad release gets a new tag.
- List them with `git tag --list "release-*"`.

## Smoke test

Run it in `RMP – Test` after the sync, with two players when you can (Test tab → Clients and Servers → **Start** with 2 Players). One player alone sees the "Waiting for players" state, which is also worth a look.

1. **Joins clean.** The Output window has no red errors from scripts on join. The HUD shows.
2. **Lobby.** The HUD pill shows "Waiting for players" with one player, then "Lobby" with a countdown once enough have joined.
3. **Voting.** After the lobby timer the pill shows "Vote!" with a countdown.
4. **A round starts.** The pill shows "GO!" and the timer counts down. Players spawn in the round's arena.
5. **Each round that exists.** Play at least one full round of each, one after another. Rounds are picked at random, so keep going until all three have run:
   - Slip-and-Slide: the camera faces down the course, and finishing or timing out scores points.
   - Hot Potato (needs 2 players): a potato is dealt about 3 s in, passes by getting close, explodes, and the holder lands on the eliminated pad.
   - Rising Soup (needs 2 players): the soup rises, platforms sink under players, and going under the soup knocks you out.
6. **Shove.** Tap or press F (hold to charge) on PC, or the round button on a phone emulator. A hit shows the white flash, burst and "BONK!", and the target gets knocked back.
7. **Ragdoll.** A shoved player ragdolls and gets back up.
8. **Elimination and spectate.** An eliminated player sees the "ELIMINATED!" banner, then the spectate camera, and the other player keeps playing.
9. **Results.** When the round ends the pill shows why (for example "TIME'S UP!" or "LAST ONE STANDING!") and the results show.
10. **Back to the lobby.** After Results everyone respawns on the lobby floor, and the next Voting phase starts without a restart.
11. **Leave and rejoin.** One player leaves mid-round. The round carries on, and the player can rejoin during the lobby.

When a new round or system ships, add its check to this list in the same PR.

## Rollback

Use it when `RMP – Live` has a problem and the fix is not ready.

1. Find the previous good tag: `git tag --list "release-*"`, newest last. The one before the bad release is the target.
2. Check it out and sync it:
   ```bash
   git fetch --tags
   git switch --detach release-YYYY-MM-DD
   rojo serve
   ```
   In Studio, with `RMP – Test` open: Plugins → Rojo → **Connect**, wait, **Disconnect**.
3. Run the smoke test above.
4. Publish `RMP – Test` to `RMP – Live` (checklist step 5).
5. Go back with `git switch main`. Do not tag the rollback. In HANDOFF §3 set the line to `Live: release-YYYY-MM-DD (rollback from release-...)`, naming both tags.
6. Fix the problem in a normal PR to `main`, then release again from the checklist with a new tag.

A rollback restores scripts only. If the bad release changed the map in Studio, undo that by hand or with Team Create history. Data saved under a newer save format may not load under the older code, so check any release that changed saved data before relying on a rollback.

## Syncing into `RMP – Test` during development

`RMP – Test` is shared through Team Create, so a sync changes the scripts for everyone who has it open.

1. **Say so first.** Post in Discord `#dev` before you sync from a branch: who, which branch, why.
2. **Last sync wins.** The next person to sync overwrites yours. If you see a message that someone else is synced, wait or ask.
3. **Sync only committed work.** Rojo also sends uncommitted edits, which nobody else can reproduce. Commit and push first.
4. **Sync `main` back when you are done.** `git switch main`, `git pull --ff-only`, `rojo serve`, Connect, then Disconnect. Post in `#dev` that Test matches `main` again.
5. **Test must match `main` before a release.** The checklist syncs `main` again at step 3, so a stray branch never reaches Live.
6. **Never publish `RMP – Test` to `RMP – Live` outside this checklist.**

### Rojo setup

Both machines need:

- The Rojo plugin: `rojo plugin install` (README, Quick start).
- Tools at the pinned versions: `rokit install` (see [TECH-STACK.md](TECH-STACK.md)).
- `rojo serve` running from the repo root with `RMP – Test` open, then Plugins → Rojo → **Connect**.

If the plugin shows a version mismatch, run `rojo plugin install` again.

## Open items

- The first dry run on `RMP – Test`, from `main`, stopping before step 5. Post the commit hash and the smoke test result on the issue, and fix any step here that did not match what happened.
