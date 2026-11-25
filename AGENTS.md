# AGENTS.md

Read **[HANDOFF.md](HANDOFF.md)** first, then follow it. It's the single source of truth for rules, ownership, current state, the code map and how to claim work.

The most important points:
- Never push to `main`. Use a branch and a pull request, and don't merge until CI is green and the change is approved.
- Check open PRs (`gh pr list`) before starting, and open a draft PR to claim your task.
- Edit scripts in `src/` only, never in Studio.
- Run `stylua src`, `selene src` and `rojo build -o build.rbxl` before pushing.
- Update HANDOFF.md §3 and §7 in the same PR as your change.
