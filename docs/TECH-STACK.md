# Tech stack

Everything this project uses, with versions and the role that owns it. **Backend** = waleedA13, **Client & content** = hatimthegoat-ui, **Front-end design** = shakoifish-dotcom (see [HANDOFF §2](../HANDOFF.md#2-who-owns-what)).

The versions come from [rokit.toml](../rokit.toml), [wally.toml](../wally.toml) and [.github/workflows/ci.yml](../.github/workflows/ci.yml). When you add, remove or upgrade a tool, change it there **and** here in the same PR.

## Game

| What | Choice | Owner |
|---|---|---|
| Engine | Roblox (Studio, latest) | Both |
| Language | Luau, `--!strict` everywhere (`.luaurc` sets strict mode) | Both |
| Code structure | Plain services (`src/server/services/`) and controllers (`src/client/controllers/`), no framework | Both |
| Shared logic | Pure modules in `src/shared/` (no `game:GetService` on load) so they can be unit tested, for example `RoundStateMachine` | Backend |
| Round state to clients | Attributes on `ReplicatedStorage.RoundState` (`Phase`, `PhaseEndsAt`), from RoundService (#11, PR #20) | Backend |
| Arenas | Built in the Team Create place `RMP – Test`, one folder per arena in `Workspace.Arenas` | Client & content |
| Reusable models | Roblox Packages owned by the Group | Client & content |
| Animations, audio, images | Uploaded to the Group, never to a personal account | Client & content (audio), Front-end design (animations, UI images) |

## Toolchain (pinned in `rokit.toml`)

Install everything with `rokit install`. CI uses the same versions.

| Tool | Version | Used for | Owner |
|---|---|---|---|
| [Rokit](https://github.com/rojo-rbx/rokit) | 1.2.0 (CI) | Installs the tools below at pinned versions | Backend |
| [Rojo](https://rojo.space) | 7.7.1 | Syncs `src/` into Studio; builds places (`default.project.json` for the game, `test.project.json` for tests) | Backend |
| [Wally](https://github.com/UpliftGames/wally) | 0.3.2 | Packages (`wally.toml`, `wally.lock`) | Backend |
| [StyLua](https://github.com/JohnnyMorganz/StyLua) | 2.6.0 | Formatting (`stylua.toml`) | Backend |
| [Selene](https://github.com/Kampfkarren/selene) | 0.32.0 | Linting (`selene.toml`) | Backend |
| [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) | 1.70.1 | Type checking in strict mode, editor autocomplete | Backend |
| [wally-package-types](https://github.com/JohnnyMorganz/wally-package-types) | 1.7.0 | Gives Wally packages their types | Backend |
| [jest-roblox](https://github.com/christopher-buss/jest-roblox-cli) | 0.4.12 | Runs Jest specs inside Roblox (hidden Studio locally, Open Cloud in CI) | Backend |
| [Gitleaks](https://github.com/gitleaks/gitleaks) | 8.30.1 | Secret scanning | Backend |
| VS Code | latest | Editor, with the Rojo, Luau LSP, Selene and StyLua extensions (`.vscode/extensions.json`) | Both |
| Git + Git LFS | 2.23 or newer | Version control (`git switch` needs 2.23+); LFS for art source files (`.gitattributes`) | Both |
| GitHub CLI (`gh`) | latest | PRs and issues from the terminal | Both |

## Packages (Wally)

| Package | Version | Where | Used for |
|---|---|---|---|
| `roblox/jest` | 3.21.0 | dev-dependency (`DevPackages/`) | Test framework |
| `roblox/jest-globals` | 3.21.0 | dev-dependency (`DevPackages/`) | `describe`, `it`, `expect` |

There are no game (runtime) packages yet. Pin exact versions and review every `wally.lock` change.

## Testing

| What | How |
|---|---|
| Framework | Jest (`roblox/jest`), spec files named `*.spec.luau` |
| Where tests live | `tests/unit/` (mirrors `src/`) and `tests/integration/`, built only into the test place |
| Local runs | `jest-roblox`, which runs the specs in a hidden Studio |
| CI runs | `jest-roblox --backend open-cloud` against the `RMP – CI` place (needs #10) |
| Workflow | Test-first: failing spec, smallest code to pass, refactor (see [CI.md](CI.md)) |
| End-to-end | Not automated: manual PR checklist plus Studio playtests |

## CI (GitHub Actions)

Details are in [CI.md](CI.md). Actions are pinned to exact commits, and Dependabot updates them weekly.

| Action | Version |
|---|---|
| `actions/checkout` | v7.0.1 |
| `CompeyDev/setup-rokit` | v0.2.1 |
| `actions/cache` | v6.1.0 |
| `actions/upload-artifact` | v7.0.2 |

Jobs: `static` (format, lint, types, build) and `security` (Gitleaks, backdoor scan) run at the same time; `test` runs after `static`. Owner: Backend.

PRs merge with regular merge commits, titled with the PR title (squash and rebase merging are off).

## Roblox services

| Service | Used for | Owner |
|---|---|---|
| Roblox Group (Community) | Owns the games, assets and revenue (#4) | Backend |
| Experiences | `RMP – Test` (Team Create), `RMP – Live` (public), `RMP – CI` (test uploads only) (#8) | Backend |
| Team Create | Building together in `RMP – Test` (#9) | Client & content |
| Open Cloud: Luau Execution | Running tests in CI (#10) | Backend |
| Open Cloud: API keys | One key, scoped to `RMP – CI` only, stored as a GitHub secret | Backend |
| Studio MCP server | Lets the agent read scripts, run Luau, playtest and take screenshots in an open Studio | Both |

## Art and content tools

| Tool | Used for | Owner |
|---|---|---|
| Roblox Studio | Building arenas and lighting (client & content); UI layout checks, VFX and animation (front-end design) | Client & content, Front-end design |
| Blender | Low-poly props and obstacles | Client & content |
| Moon Animator 2 | Animations | Front-end design |
| Figma | UI mockups (HUD, menus, shop) | Front-end design |
| Audacity | Sound effects | Client & content |
| CapCut | Editing the TikTok and Shorts clips | Client & content |

Original or licensed assets only (third_party/LICENSES.md): no copyrighted songs or clips, no real people, no brand logos.

## Team and accounts

| What | Used for | Owner |
|---|---|---|
| GitHub (private repo) | Code, issues, PRs, CI | Backend |
| Discord | Team chat and GitHub notifications (#6) | Backend |
| TikTok and YouTube Shorts | Clips (posted by the owner) | Backend (accounts), Client & content (clips) |

## Agent tooling

| What | Used for |
|---|---|
| Issue agent prompts | Every issue has a prompt that runs the task the same way each time ([ISSUES.md](ISSUES.md)) |
| Roblox skills (`roblox-skills` 1.1.4) | Roblox reference for the agent: Luau, networking, physics, UI, testing, Open Cloud and more |
| Workflow skills (`superpowers`) | Test-first, verification before claiming done, code review |
| `game-superpowers` | Game feel, pacing and polish |

## Planned (not added yet)

| What | When | Owner |
|---|---|---|
| ProfileStore (session-locked saving) | Week 2: saving data | Backend |
| Monetization: developer products, game passes | Week 3 | Backend |
| Roblox Ads Manager | After launch | Backend |
| AnalyticsService events (round started, finished, quit mid-round) | Week 3–4 | Backend |
