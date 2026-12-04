# AGENTS.md

Read **[HANDOFF.md](HANDOFF.md)** first, then follow it. It's the single source of truth for rules, ownership, current state, the code map and how to claim work. The tools and versions are in [docs/TECH-STACK.md](docs/TECH-STACK.md). New teammates set up their machine and agent (plugins, MCP servers, Obsidian vault) with [docs/ONBOARDING.md](docs/ONBOARDING.md) and run its verification checklist before their first task. If the session-start check says setup isn't finished, tell the person and suggest `/onboard` before starting any issue.

The most important points:
- Never push to `main`. Use a branch and a pull request, and don't merge until CI is green and the change is approved.
- Keep the Obsidian app open (with the `rmp-vault` vault) whenever you work. Its Obsidian Git plugin pulls and pushes the vault only while it runs. The repo's agent hook (`tools/agent/check-obsidian.sh`) checks this on every prompt and opens Obsidian if it's closed; if your agent has no hooks, check it yourself before starting, and if Obsidian is closed, ask the person to open it.
- Before starting an issue, read the team's Obsidian vault ([waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault), cloned next to this repo): `git pull --rebase` it, search for the issue's topic, read every matching note and follow their `[[links]]` one level out. Say in the PR which notes you read. When done, add what you learned to the vault (HANDOFF §4, "Read the vault first").
- Work from GitHub issues. Pick from your role label the lowest `Order` with its dependencies closed, then the highest priority, and follow the issue's **Agent prompt** ([docs/ISSUES.md](docs/ISSUES.md)).
- Check open PRs (`gh pr list`) before starting, and open a draft PR to claim your task.
- Pull both repos before you start and before you push:
  - **Game repo ([waleedA13/ragdoll-meme-party](https://github.com/waleedA13/ragdoll-meme-party)):** branch from an up-to-date `main` (`git pull --ff-only`), and before every push run `git fetch origin` and merge the branch your PR targets (`git merge origin/main`, or the PR below if stacked), fix conflicts and re-run the checks. Merge, never rebase or force-push.
  - **Vault ([waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault)):** `git pull --rebase` its `main` before you read it for an issue. To write back: pull again, add your note, commit, push. Rebase is fine here because the vault has no branches or PRs.
  - Details: HANDOFF §1 rule 11, §4.
- Never start an issue labeled `status: blocked`. Update labels right after opening a PR and after a merge: fix the issue's labels, and remove `status: blocked` from issues whose dependencies are now all closed (HANDOFF §4).
- Start every issue and PR title with `[I-<issue number>]`. A PR uses the number of the issue it belongs to.
- Check every issue and PR against the player personas in [docs/PERSONAS.md](docs/PERSONAS.md): fill in the Personas field or section, and run the "Before calling work done" checks.
- Stay in your role's area (HANDOFF §2): backend = waleedA13, client & content = hatimthegoat-ui, front-end design = shakoifish-dotcom. Pick issues with your role label. Between the two client roles, the issue's role label decides: gameplay behaviour is client & content, how it looks and animates is front-end design.
- Edit scripts in `src/` only, never in Studio.
- Write the failing test first, then the code (see [docs/CI.md](docs/CI.md)).
- Run `stylua src tests tools jest.config.luau`, `selene src tests tools`, `rojo build -o build.rbxl` and `jest-roblox` before pushing.
- Update HANDOFF.md §3 and §7 in the same PR as your change. Request a review from your role's reviewer (HANDOFF §2: backend and client & content review each other, client & content reviews front-end design, and front-end design can also review client & content and backend; one approval is enough), and don't merge until it's approved. PRs merge with a regular merge commit.
