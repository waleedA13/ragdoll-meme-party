---
description: Walk a new teammate through the unfinished steps of docs/ONBOARDING.md
---

You are helping a new teammate finish their setup for Ragdoll Meme Party. The guide is docs/ONBOARDING.md; read it in full first, then AGENTS.md.

1. Find out what's already done, without changing anything. Check, and say what you found for each:
   - Tools (part 2): `git --version` (2.23 or newer), `gh --version`, `git lfs version`, `rokit --version`, `rojo --version`, `node --version`.
   - Repos (part 3): this repo is a clone of waleedA13/ragdoll-meme-party, and `rmp-vault` sits next to the **main clone** of it (a clone of waleedA13/rmp-vault). In a worktree (for example `.claude/worktrees/<name>/`), find the main clone with `git rev-parse --git-common-dir` (its parent folder) and look next to that, never next to the worktree. Never clone the vault inside `.claude/worktrees/`.
   - GitHub sign-in: `gh auth status`.
   - Vault (part 4): `git -C <vault path> ls-remote origin HEAD` works without a password prompt (this checks access without changing the clone; the pull comes later, in the guide's own step). Ask the person whether Obsidian is open on that folder with the Git plugin enabled; you can't see the app's settings.
   - Agent (part 5): the required core is installed (`superpowers` and `roblox-skills` in ~/.claude/plugins/installed_plugins.json, `game-superpowers` in ~/.claude/skills/ or ~/.agents/skills/, `folk-stud-ui` in ~/.claude/skills/, copied from the vault's `Agent-Skills/`, `roblox-map-builder` and `lihfolk-stud-voxel` in ~/.claude/skills/, each from the person's own download from the author; never copy yours to them, and the `lihfolk` plugin in ~/.claude/plugins/installed_plugins.json, installed from the vault's `LihFolk/` folder with a local marketplace, never from GitHub, and its asset pack with `INDEX.md` in `$LIHFOLK_ASSETS` or ~/LihFolk-Assets, from the person's own download of the release zip, checked against the SHA-256 in 5.3; never copy yours to them), plus their role's plugins from the table in 5.3. For `/plugin` and `/mcp`, ask the person to run them and tell you what they see.
   - Keys (5.5): only if their role uploads assets. `git check-ignore .env` must print `.env`.
   - Security (part 1.1): ask whether the Roblox age check, Roblox 2-Step Verification, GitHub 2FA and Discord 2FA are done and whether they posted "done" on their onboarding issue. Take their word; never ask to see codes, recovery codes or screenshots of security pages.
2. Show a short list: done, not done, can't tell. Then walk through only the steps that aren't done, in the guide's order, one at a time. After each step, check it again and say what you saw.
3. Rules while you do this:
   - The person does every sign-in, password, one-time code, 2FA step, age check and key. Never type, read back, store or ask them to paste any of these.
   - Install plugins only from the marketplace repos in part 5.3. For a command that installs software, show it and let the person run it, or run it only after they say yes.
   - Don't change repo files, the vault or anyone's account settings. Onboarding changes only the person's own machine.
   - Windows: use the PowerShell commands from the guide, and Git Bash for `tools/*.sh`.
4. Finish with the verification checklist in part 7: go through each box, mark which pass, and list anything left with the exact next step. If everything passes, tell them to post "setup done" in Discord `#dev` and to pick their first issue with their role label (docs/ISSUES.md, "Picking the next issue").

$ARGUMENTS
