# Contributing

## Branches
- `main` is always playable. Nobody pushes to it directly.
- One branch per task: `feat/round-voting`, `fix/ragdoll-desync`, `round/slip-and-slide`, `art/lobby`.
- Keep pull requests small (under ~400 changed lines). Squash-merge.

## Commits
Conventional style: `feat: add round voting`, `fix: ragdoll desync on mobile`, `chore: bump rojo`.

## Reviews
- Every PR needs 1 approval and green CI.
- Anything in `src/server/` that handles client input must validate on the server.

## Studio rules
- Never edit scripts in Studio while Rojo manages them. Edit in VS Code.
- Builders: each person owns a folder in Workspace (one arena each). Announce in Discord before touching someone else's.
- Upload animations, audio and images **to the Group**, not your personal account.

## New meme round checklist
1. Original assets only. No copyrighted songs or clips, no real people's faces or names.
2. Round is fun with the meme removed.
3. Works on mobile (touch controls, low-end device).
4. 60–90 seconds long.
