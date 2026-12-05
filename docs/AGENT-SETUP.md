# Agent setup (client & content, front-end design)

New teammate? Start with [ONBOARDING.md](ONBOARDING.md); it links back here for the Studio and asset-upload steps.

How to connect a coding agent to everything client & content and front-end design work needs: GitHub, the repo toolchain, **Roblox Studio** (through Studio's built-in MCP server) and, once the owner allows it, group-owned asset uploads. Issue #46.

**You** do every sign-in, password, one-time code and key yourself. The agent never types them, never sees them, and never stores them.

## What comes from the owner

| Need | Issue | Until then |
|---|---|---|
| Group exists | #4 | Done |
| Edit access to `RMP – Test` (Team Create) | #9 | Connect the agent to a local Baseplate instead |
| Permission to create a group API key | #45 | Done |
| Group role may create group items (**Manage development items**) | Owner, see step 6 | Done for Developer |
| CI tests with the Open Cloud key | #10 | Run `jest-roblox` locally |

## 0. Repo rules in every session

Claude Code loads the repo's `CLAUDE.md`, which imports `AGENTS.md` (`@AGENTS.md`), so in this repo the rules load by themselves. Other agents don't read `AGENTS.md` on their own. If you use one of those, or start sessions outside the repo folder, add this line to your agent client's **user-level** instructions file, the one it loads at the start of every session, outside the repo (for example `~/.claude/CLAUDE.md` for Claude Code):

```text
In the ragdoll-meme-party repo, read AGENTS.md and HANDOFF.md before starting any task, and follow them. If an issue has an Agent prompt, follow it too.
Before starting any Ragdoll Meme Party issue, read the team's Obsidian vault (waleedA13/rmp-vault, cloned next to the game repo): git pull --rebase it, search it for the issue's topic, read every matching note and follow their [[links]] one level out. Say which notes you read and what they change. When done, write what you learned back to the vault (author: agent).
```

Clone the vault next to this repo once, and open it in Obsidian with the Obsidian Git plugin (the vault's README has the setup):

```powershell
gh repo clone waleedA13/rmp-vault ../rmp-vault
```

**Keep Obsidian open while you work.** The vault's Obsidian Git plugin only pulls and pushes while the app runs. The repo ships an agent hook (`.claude/settings.json` runs `tools/agent/check-obsidian.sh` at session start and on every prompt) that opens Obsidian if it's closed. Your agent asks you to trust the repo's settings the first time; accept it so the hook runs. On Windows the hook runs in Git Bash (the shell the agent already uses there, and the one `tools/assets/*.sh` need). It finds Obsidian with `tasklist` and opens it through PowerShell: first the default install path (`%LOCALAPPDATA%\Programs\Obsidian\Obsidian.exe`), then the `obsidian://` link the installer registers. WSL works the same way.

**Check it:** start a new session in the repo and ask the agent "What must you read before starting a task here?". It should name `AGENTS.md`, `HANDOFF.md` and the vault without you pointing it there.

`AGENTS.md` stays the one place for repo rules. The repo's `CLAUDE.md` only imports it; never write rules there (HANDOFF §7, #124).

## 1. GitHub

```powershell
gh auth login
```
Pick **GitHub.com → HTTPS → Login with a web browser** and finish in the browser yourself. Then:

```powershell
git lfs install
```
```powershell
gh issue list
```
`gh issue list` printing the open issues means the agent can read issues and open PRs.

## 2. Toolchain

From the repo root, on an up-to-date `main`:

```powershell
rokit install
```
```powershell
wally install
```
```powershell
rojo build -o build.rbxl
```
```powershell
jest-roblox
```
All four must pass. `rokit install` may ask you to trust each tool once. `jest-roblox` runs the specs in a hidden copy of Studio, so **Studio must be installed and signed in** (see Troubleshooting).

## 3. Studio MCP (official, built into Studio)

1. In Studio, open **Assistant → ⋯ → Manage MCP Servers**.
2. Turn on **Enable Studio as MCP server**.
3. Use **Quick connect** for your agent client, or add the stdio config it shows, then restart the client.
4. A green indicator shows the connected client.

Use only this built-in server, not older community MCP servers.

## 4. Check the connection

On a **local Baseplate** (File → New → Baseplate), have the agent do each of these. Tick them off:

- [ ] List the open Studio places and pick this one.
- [ ] Read the Explorer tree (for example, list `Workspace`'s children).
- [ ] Create a test Part in `Workspace`, then delete it.
- [ ] Start a playtest, run a line on the server (for example, count players), then stop it.
- [ ] Read the Output window.

**With Rojo:** run `rojo serve`, then in Studio click **Plugins → Rojo → Connect** and **Accept**. The agent should then see `ServerScriptService.Server`, `StarterPlayerScripts.Client` and `ReplicatedStorage.Shared`.

**After #9:** repeat the list in `RMP – Test` with Team Create on. You should see `RMP – Test` in the Group's games, and **not** `RMP – Live` or `RMP – CI`.

## 5. Rules for the agent in Studio

- Build and edit **only** inside `Workspace.Arenas.<your claimed round>` and Group Packages you own (HANDOFF §6).
- **Never edit scripts in Studio.** Scripts come from `src/` through Rojo, and Rojo overwrites Studio edits (HANDOFF §1.6).
- **Never publish** to `RMP – Live`, and never change game settings, permissions or monetization.
- Studio MCP can change **any open place**. Only connect clients you trust, and close other places while it works.
- Arena layouts that should survive go in a builder script under `tools/arenas/` (HANDOFF §5), so they can be rebuilt in any place.
- Original or licensed assets only (third_party/LICENSES.md). No Toolbox models with scripts, no copyrighted audio or images (HANDOFF §1.8).

## 6. Asset uploads

Needs #45 (create group keys) and a group role that may create group items (see below).

1. Create **your own** key in Creator Hub with the **Group** selected (not your personal account): **All tools → Open Cloud → API Keys → Create API Key**. Name it `<github-name>-assets`. Under Access Permissions pick **`assets`** (not `asset-permissions`) and tick **read** and **write** only. Set an expiry (about 90 days) and an IP restriction if you can.
2. Copy [`.env.example`](../.env.example) to `.env`, paste the key after `ROBLOX_ASSETS_API_KEY=` and put the Group's numeric ID after `ROBLOX_GROUP_ID=` (`upload.sh` needs both). `.env` is in `.gitignore`. Don't screenshot or paste the page that shows the key.
3. **Nothing loads `.env` by itself.** Roblox tools and PowerShell ignore it. The scripts in `tools/assets/` read it themselves (`env.sh`, which parses it without running it) and pass the key to `curl` through stdin, so it never shows up in a command line or the output. Run them from the repo root in Git Bash, or in bash/zsh on macOS.
4. Check the key without uploading anything:
   ```bash
   bash tools/assets/check-key.sh
   ```
   It should show your key's name, scope `asset` with `read` and `write`, `"enabled":true` and `"expired":false`.
5. Upload an original file as a group-owned asset:
   ```bash
   bash tools/assets/upload.sh Decal path/to/image.png "Display name" "Description"
   ```
   It waits for the upload, then re-reads the asset and confirms the Group owns it (a key missing the write scope can look like it worked). It prints the `rbxassetid://` to use.
   Supported files: Decal png, jpg, bmp, tga; Audio mp3, ogg, wav, flac; Model fbx, glb (export `.gltf` as `.glb`). If it says the upload is still processing after about 2 minutes, don't upload the file again: it prints the operation to check later.
6. **Group role permission:** the key only works if your group role may create group items. If the upload says `PERMISSION_DENIED ... unauthorized to create an Decal asset as Group`, the key is fine but the owner must give your role **Manage development items** (Community → Roles → your role → Permissions).
7. The agent never prints, commits or pastes the key.
8. Asset types the Assets API doesn't support (for example some animations) still go through Studio, published to the Group.

## 7. Other apps (optional)

If you connect the agent to other tools (for example a 3D or image editor), use only official or widely used connectors, list them here, and keep the same rules: no secrets in the repo, original assets only.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `jest-roblox` fails with "Studio did not start the run within 45000ms" | Studio is signed out, so the hidden copy sits on the login screen. Turning on 2-Step Verification signs you out everywhere. Open Studio normally, sign in, then run `jest-roblox` again. To see what the hidden Studio is doing, run `jest-roblox --headed --no-hiddenDesktop`. |
| `jest-roblox <spec file>` says "No project contains the requested file(s)" | Known issue in jest-roblox 0.4.12 (HANDOFF §3). Run the whole suite with `jest-roblox`. |
| Rojo "Could not start the Rojo server on 127.0.0.1:34872" | Another `rojo serve` is already running. Use that one, or stop it first. |
| Rojo shows a WebSocket error in Studio | The `rojo serve` it was connected to stopped. Start `rojo serve` again, then click **Connect**. |
| The agent's server code can't see a service's internal state during a playtest | Code run by the agent lives in a separate Luau VM, so `require` gives it a fresh copy of the module. Check behavior (attributes, instances, Output) instead, and keep internal-state checks in specs. |
| `rokit` says a tool "has not been marked as trusted" | Run `rokit trust <owner/tool>` for each one listed, then `rokit install`. |
