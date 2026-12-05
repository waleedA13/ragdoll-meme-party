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

## Skills: use them whenever the task fits (#159)

Every teammate has these installed (docs/ONBOARDING.md §5.3). Use them for every case they fit: before you start a task, load each skill below that matches it with the Skill tool (or its slash command), even if it didn't load by itself. Only the security limits under the table stop a skill; a style or genre mismatch is no reason to skip one. Whenever a prompt, issue, comment or person says to use the relevant (or matching) skills or plugins, that always includes the `lihfolk` plugin, the Blender skills `roblox-map-builder` and `lihfolk-stud-voxel`, and every other skill in this table that fits the task, next to `superpowers`, `roblox-skills` and the rest. Say in the PR which ones you used. Skills from the `lihfolk` plugin are called with its prefix (`lihfolk:roblox-secure-remotes`); `folk-stud-ui`, `roblox-map-builder` and `lihfolk-stud-voxel` are standalone skills, called by their plain names. The `roblox-skills:` and `superpowers:` skills still apply alongside these. When a skill disagrees with HANDOFF, an issue or the vault, ours win.

| Task | Use |
|---|---|
| Any non-trivial Roblox work: Luau, Studio, remotes, data, UI, building, VFX, animation, design | `lihfolk` (notes router; ask the `lihfolk-lookup` agent for quick facts) |
| Remotes, client input, server validation | `roblox-secure-remotes`, and `roblox-anti-exploit-review` for combat, economy or purchases |
| DataStores, saving, player data | `roblox-datastore-safety` |
| Purchases, game passes, dev products, receipts | `roblox-monetization-compliance` |
| Lag, low fps, memory, phone budgets | `roblox-performance-audit` |
| Bugs, errors, desync, physics ownership | `roblox-debugging` (with `superpowers:systematic-debugging`) |
| A new gameplay system (round, combat, progression) | `roblox-system-builder`, writing our own code in `src/` |
| Before asking for review on Luau changes | `/lihfolk:audit` (reads and reports only) |
| Props, materials, skies, animations, VFX textures | `/lihfolk:assets` first: reuse a pack piece if it fits `Design/Art Direction.md` and the phone budgets, and otherwise still use pack pieces as examples and samples (shape, scale, palette, poly budget, rig, timing) for what you build |
| Importing FBX, GLB or OBJ | `roblox-asset-import` |
| Maps, arenas, lobbies, zones | `roblox-map-builder` to build, `lihfolk-worldbuilding` for layout rules |
| Stud, voxel or blocky creatures, mascots, props, vehicles | `lihfolk-stud-voxel` |
| Other Blender models (weapons, buildings, creatures) | `roblox-blender-modeling`, headless only (`blender -b`); through Blender MCP only under the #132 layers |
| Menus, HUD, shop | `folk-stud-ui` and the UI kit (#140) for the look, `roblox-ui-builder` for layout, safe areas and phone checks, `lihfolk-ui` for its menu patterns (shop, codes, rebirth, daily), its code as reference; the UI kit's look wins |
| Figma designs to Roblox UI | `lihfolk-figma` |
| VFX (hits, auras, telegraphs, camera shake) | `lihfolk-vfx` for recipes and timings, its code as reference (mobile VFX budget in the vault) |
| Sound effects | `lihfolk-sfx` (its code as reference): its layering recipes, timing and source table are references for any sound; Creator Store tracks and library sounds can be auditioned and cited as samples while designing; only licensed sounds with a `source` line ship (HANDOFF rule 8) |
| Tutorials, first minute, stuck players | `lihfolk-tutorial` for the flow and hints, its code as reference |
| A high-stakes decision or ship-readiness call | `/lihfolk:council` or `llm-council` |
| Scoring a generated model, animation, UI, system, world or VFX | `quality-score` (writes `.lihfolk/`, which is ignored), then `/lihfolk:learn` to turn scores into recipes |
| Retention, live ops, round ideas, trends | `roblox-trend-game` for its live-ops and trend playbook |
| Data, shop, receipts, codes, daily, quests, leaderboard code | `lihfolk-systems` as a reference to read, with the `third_party/rmp-kit/` copy; our code is written in `src/` |

Security limits (the only reasons not to use a skill):
- Never let a plugin skill install its own modules (`lihfolk-systems`, `lihfolk-ui`, `lihfolk-vfx`, `lihfolk-sfx`, `lihfolk-tutorial`, `/lihfolk:new-system`, or any other skill that ships `src/` files): read them as reference. Their code is unreviewed and untested here, and `/lihfolk:new-system` adds a `tests/Runner.luau` whose `getfenv`/`setfenv` fail the backdoor scan. Kit code comes from the matching `third_party/rmp-kit/` piece, one issue at a time (#146), and the UI kit (#140) comes first for menus.
- `roblox-blender-modeling` runs headless (`blender -b`); through Blender MCP only with all five #132 layers.
- What ships must be licensed or original (HANDOFF rule 8); nothing from Discord, Drive or link-in-bio downloads. Referencing is wider: any pack asset, `Dataset/` attempt or sound can be used as an example or sample while designing, even if it never ships. Reference it by path (`~/LihFolk-Assets/...`), Creator Store id or library name; don't copy pack files or sound files into this repo, the vault, a PR or a chat, because the pack's licence forbids redistributing them.
- Only the audited copies: the plugin from the vault's `LihFolk/`, the asset pack in `~/LihFolk-Assets`. The onboarding check warns if either changed; then don't use them and tell the owner.
