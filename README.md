# Ragdoll Meme Party

A physics party game for Roblox with new meme-themed rounds every week.

> **New to the team? Start with [docs/ONBOARDING.md](docs/ONBOARDING.md)** (accounts, tools, Obsidian vault, agent plugins and MCP, verification checklist).
>
> **Before starting any work, read [HANDOFF.md](HANDOFF.md).** It covers the rules, who owns what, current state, and how to claim tasks without conflicts. Then read the notes on your issue's topic in the team's Obsidian vault, [waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault) (HANDOFF §4).

## Team roles

| | **Backend: waleedA13** (`role: backend`) | **Client & content: hatimthegoat-ui** (`role: client & content`) | **Front-end design: shakoifish-dotcom** (`role: front-end design`) |
|---|---|---|---|
| **Focus** | Server, data, pipeline | How the game plays, sounds and feels on the client | How the game looks and moves: UI, animation, VFX |
| **Code** | `src/server/` and server-side logic in `src/shared/` (state machines, scoring, Types, Remotes) | `src/client/` gameplay controllers and client-facing modules in `src/shared/` | New UI, VFX and animation modules in `src/client/`, UI style and layout config in `src/shared/` |
| **Systems** | Round loop, round rules and scoring, data saving, remotes, server validation and anti-exploit, network ownership, purchase receipts, analytics | Ragdoll and game feel, controls and mobile input, camera, sound, wiring HUD and menus to game state | Visual design and UX of HUD, menus and shop, UI motion, animations, VFX, mobile layout and readability, research on all of these |
| **Studio** | n/a | Arenas and maps in `RMP – Test`, lighting, Group Packages | VFX and UI assets, animations published to the Group |
| **Pipeline** | CI, `rokit.toml`, `wally.toml`, Rojo projects, tests, Open Cloud, Dependabot | n/a | n/a |
| **Accounts and money** | Group, experiences, keys, publishing to Live, payouts, Discord, socials | Records and edits clips (the owner posts them) | n/a |
| **Reviews** | Client & content PRs | Backend and front-end design PRs | Client & content PRs (either this approval or backend's is enough) |

- Pick issues with your role label (see [docs/ISSUES.md](docs/ISSUES.md)).
- hatimthegoat-ui and shakoifish-dotcom share client-side visuals and agree on design direction together (vault: `Design/Art Direction.md`). The issue's role label decides who owns a PR.
- `Config.luau`, `Types.luau` and `Remotes.luau` are shared: small edits only, reviewed by another role's owner.
- Anything labeled `needs: owner` stays with waleedA13.
- Full details in [HANDOFF.md §2](HANDOFF.md#2-who-owns-what).

**Tech stack:** every tool, version and owner is listed in [docs/TECH-STACK.md](docs/TECH-STACK.md).

## Quick start (every teammate, once)

The full setup, including Obsidian, agent plugins, MCP servers and a verification checklist, is in [docs/ONBOARDING.md](docs/ONBOARDING.md). The short version:

1. Install tools (Windows; on a Mac, see [docs/CI.md](docs/CI.md), "Mac setup"):
   ```powershell
   winget install --id Git.Git -e
   winget install --id GitHub.cli -e
   winget install --id Microsoft.VisualStudioCode -e
   winget install --id Rojo.Rokit -e
   ```
   Restart the terminal, then run `rokit self-install`.
2. Clone the repo and install the pinned toolchain:
   ```powershell
   gh repo clone waleedA13/ragdoll-meme-party
   cd ragdoll-meme-party
   rokit install
   wally install
   git lfs install
   ```
3. Open the folder in VS Code and accept the recommended extensions.
4. In Roblox Studio, install the **Rojo** plugin (`rojo plugin install`).

## Daily workflow

Pick an issue with your role label and claim it ([HANDOFF §4](HANDOFF.md#4-how-to-claim-work-prevents-conflicts)), then:

```powershell
git switch main
git pull --ff-only
git switch -c feat/my-feature
rojo serve
```
In Studio: open the team's place, Plugins → Rojo → **Connect**. Edit code in VS Code only. Studio edits to synced scripts get overwritten.

When done: commit, `git push -u origin feat/my-feature`, open a pull request titled `[I-<issue>] <type>: <summary>`, update HANDOFF, get the reviewer's approval (see "Reviews" above), then merge (regular merge commit).

## What lives where

| Thing | Where | Why |
|---|---|---|
| All scripts (`.luau`) | This repo, `src/` | Branches, reviews, history |
| Map, round arenas, lighting | Team Create place in Studio | Building is visual; Git can't merge place files |
| Reusable models (props, traps) | Roblox **Packages** owned by the Group | Versioned by Roblox, auto-update everywhere |
| Animations, audio, decals | Uploaded **to the Group** | Only group-owned animations/audio play in a group game |
| Source art (`.blend`, `.psd`, `.wav`) | `art-source/` via Git LFS | Large binaries; lock before editing (`git lfs lock`) |

## Folder map

```
src/server/   → ServerScriptService.Server
src/client/   → StarterPlayer.StarterPlayerScripts.Client
src/shared/   → ReplicatedStorage.Shared
Packages/     → ReplicatedStorage.Packages (generated by wally, not committed)
tests/        → ReplicatedStorage.Tests      (test.project.json only, never in the live game)
DevPackages/  → ReplicatedStorage.DevPackages (Jest; test.project.json only)
```

## Checks (run before pushing; CI runs these too)

```powershell
stylua src tests tools jest.config.luau
selene src tests tools
rojo build -o build.rbxl
jest-roblox
```
`jest-roblox` builds a test place and runs every spec in a hidden Studio (Studio must be installed and logged in). For the full pipeline, the test-first workflow and Mac commands, see [docs/CI.md](docs/CI.md).

See [CONTRIBUTING.md](CONTRIBUTING.md) for branch and commit rules.
