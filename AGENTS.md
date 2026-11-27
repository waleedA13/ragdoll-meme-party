# AGENTS.md

Read **[HANDOFF.md](HANDOFF.md)** first, then follow it. It's the single source of truth for rules, ownership, current state, the code map and how to claim work. The tools and versions are in [docs/TECH-STACK.md](docs/TECH-STACK.md).

The most important points:
- Never push to `main`. Use a branch and a pull request, and don't merge until CI is green and the change is approved.
- Work from GitHub issues. Pick from your role label the lowest `Order` with its dependencies closed, then the highest priority, and follow the issue's **Agent prompt** ([docs/ISSUES.md](docs/ISSUES.md)).
- Check open PRs (`gh pr list`) before starting, and open a draft PR to claim your task.
- Never start an issue labeled `status: blocked`. Update labels right after opening a PR and after a merge: fix the issue's labels, and remove `status: blocked` from issues whose dependencies are now all closed (HANDOFF §4).
- Start every issue and PR title with `[I-<issue number>]`. A PR uses the number of the issue it belongs to.
- Check every issue and PR against the player personas in [docs/PERSONAS.md](docs/PERSONAS.md): fill in the Personas field or section, and run the "Before calling work done" checks.
- Stay in your role's area (HANDOFF §2): backend = waleedA13, client & content = hatimthegoat-ui. Pick issues with your role label.
- Edit scripts in `src/` only, never in Studio.
- Write the failing test first, then the code (see [docs/CI.md](docs/CI.md)).
- Run `stylua src tests jest.config.luau`, `selene src tests`, `rojo build -o build.rbxl` and `jest-roblox` before pushing.
- Update HANDOFF.md §3 and §7 in the same PR as your change. Request a review from the other teammate, and don't merge until it's approved. PRs merge with a regular merge commit.
