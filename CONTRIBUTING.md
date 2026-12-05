# Contributing

## Branches
- `main` is always playable. Nobody pushes to it directly.
- One branch per task (one issue): `feat/round-voting`, `fix/ragdoll-desync`, `round/slip-and-slide`, `art/lobby`, `docs/…`, `chore/…`.
- Keep pull requests small (under ~400 changed lines). Merge with a regular merge commit (squash and rebase merging are turned off).

## Titles and commits
- Every issue and PR title starts with `[I-<issue number>]`. A PR uses the number of the issue it belongs to: `[I-12] feat: ragdoll system`.
- Commits: conventional style, `feat: add round voting`, `fix: ragdoll desync on mobile`, `chore: bump rojo`.

## Reviews
- Every PR needs the reviewer's approval and green CI. Backend and client & content review each other, and client & content reviews front-end design (README, "Team roles"). Front-end design can also review client & content and backend PRs, and its approval alone is enough to merge.
- Update HANDOFF.md in the same PR.
- Anything in `src/server/` that handles client input must validate on the server.

## Studio rules
- Never edit scripts in Studio while Rojo manages them. Edit in VS Code.
- Builders: each arena is a folder in `Workspace.Arenas.<RoundName>`, owned by whoever claimed it. Announce in Discord before touching someone else's.
- Upload animations, audio and images **to the Group**, not your personal account.

## New meme round checklist
1. Original or licensed assets only (licensed ones listed in third_party/LICENSES.md). No copyrighted songs or clips, no real people's faces or names.
2. Round is fun with the meme removed.
3. Works on mobile (touch controls, low-end device).
4. 60–90 seconds long.
