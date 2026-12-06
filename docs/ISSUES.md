# Issues, labels and agent prompts

Every piece of work is a GitHub issue. Each issue says **what order** it's done in, **how important** it is, and has an **agent prompt** that can be pasted into the agent's session to run it.

## Titles

**Every issue and PR title starts with `[I-<issue number>]`.**
- Issue: its own number, for example `[I-12] Ragdoll system: ...`. Create the issue, then edit the title to add its number.
- PR: the number of the issue it belongs to, for example `[I-12] feat: ragdoll system`. The description still says `Closes #12` (or `Part of #12` if it doesn't finish the issue).
- A PR with no issue: create the issue first, then use its number.
- The merge commit is titled with the PR title (a repo setting), so `main`'s history carries the issue number too.

## Labels

| Label | Meaning |
|---|---|
| `Order 1` … `Order 5` | **Sequence.** Order 1 has no open dependencies. A higher order starts once the issues it lists under "Depends on" are closed. Issues with the same order can run in parallel. |
| `P0` | Critical: blocks other work or launch. Do now. |
| `P1` | High: needed for this milestone. |
| `P2` | Medium: should happen this milestone, can slip. |
| `P3` | Low: nice to have. |
| `type: feature` / `chore` / `art` / `marketing` | Kind of work |
| `area: server` / `client` / `shared` / `studio` | Where the work happens (`studio` = the Team Create place) |
| `status: blocked` | Can't start or merge until every issue under "Depends on" is closed. Remove it as soon as the last one closes. |
| `needs: owner` | Only the owner (waleedA13) can do it: accounts, money, keys, posting |
| `role: backend` | Backend role, waleedA13: server, data, networking, security, CI/pipeline, accounts |
| `role: client & content` | Client & content role, hatimthegoat-ui: client gameplay, controls, camera, game feel, Studio building, audio, clips |
| `role: front-end design` | Front-end design role, shakoifish-dotcom: UI/UX design and implementation, UI motion, animation, VFX, visual design research |

Milestones: `Week 0 – Setup`, `Week 1 – First round`, `Week 2 – Round system`, `Week 3 – Monetization & polish`, `Week 4 – Launch`.

## Picking the next issue

1. Open the current milestone.
2. Filter by **your role label** and skip anything labeled `status: blocked`. Take the **lowest Order** whose "Depends on" issues are all closed.
3. Within that, take the **highest priority** (P0 before P1).
4. Read the vault notes on the issue's topic (HANDOFF §4, "Read the vault first").
5. Claim it (HANDOFF §4): assign yourself and open a draft PR titled `[I-<n>] <type>: <summary>` that says `Closes #<n>`. Then update the issue's labels (below).

## Keeping labels up to date

Labels only help if they're right. Update them at these points:

| When | What to do |
|---|---|
| You create an issue | Add one Order, one priority, one role, the type and area labels. Add `status: blocked` if any issue under "Depends on" is still open. |
| You open a PR | Check the issue's labels still match the work (role, Order, priority, type, area). Fix any that changed. |
| A PR merges and closes its issue | Find the open issues that list it under "Depends on". For each one whose dependencies are now all closed, remove `status: blocked`. |
| The scope or dependencies change | Update the labels and the "Depends on" field together. |

To find the issues that a closed issue unblocks:

```powershell
gh issue list --label "status: blocked" --search "#<closed issue> in:body"
gh issue edit <n> --remove-label "status: blocked"
```

## Writing a new issue

Use the **Task** issue form. Fill in every field, including **Personas** (who the work helps or could hurt, from [PERSONAS.md](PERSONAS.md)), add one Order label, one priority label, one role label, the type and area labels and the milestone. Paste one of the prompt templates below into the "Agent prompt" field and fill in the `<...>` parts.

**A new screen or menu needs two client-side issues** (HANDOFF §2): a `role: front-end design` issue for its look, layout and motion, and a `role: client & content` issue that wires it to game state. Write both up front, and make the wiring issue depend on the design one (or on a shared layout contract written in the design issue), so neither role waits to find out it's needed.

**Every Agent prompt starts by telling the agent to read `AGENTS.md` and `HANDOFF.md`, then the team's Obsidian vault.** Agents don't load `AGENTS.md` on their own, so the prompt is often the only way they see the repo rules. Both templates below already do this; keep those steps when you edit them.

**Every client-side issue (`role: client & content` or `role: front-end design`) has a Design research section** (art, models, animations, VFX, sound, UI, UX). Put it in the description, above the Agent prompt, and paste the same text into the Agent prompt just before `Rules:`. Use the block in [Client-side design research block](#client-side-design-research-block) as it is; change it only to add issue-specific references.

### Client-side design research block

```text
Design research (client & content and front-end design work: art, models, animations, VFX, sound, UI, UX):
1. Research before you build. For each part of this issue (model, animation, VFX, sound, HUD, flow), find how strong Roblox games and other well-made games handle the same moment (Studio playtests, Roblox games, YouTube or TikTok clips). Save small screenshots in the vault's `Assets/refs/` folder (as `Design/Art Direction.md` asks) and link them from the issue's vault note, with two or three lines per reference on what makes it work. Don't commit screen recordings to the vault: attach them to the PR or link the source clip.
2. References are for study only. Everything we ship is original or licensed (HANDOFF rule 8): never trace, copy or re-export another game's art, audio or UI. The one exception is a Creator Store asset that passes the insert_asset check in step 4, and only with the owner's OK. LihFolk Asset Pack pieces (`/lihfolk:assets`, including `Dataset/`) and `lihfolk-sfx` sounds are good examples and samples too, even when they don't ship: cite them by path (`~/LihFolk-Assets/...`), Creator Store id or library name, and don't copy their files into the vault or repo (licence).
3. Check the vault design rules first: `Design/Art Direction.md`, `Design/Quality Standards.md`, `Research/VFX/` (mobile VFX budget, signature colour), `Research/UI-UX/`, `Research/Game-Feel/`. Explain in the PR where your design follows them and where it doesn't. Menus and HUDs use only the UI kit's pieces (docs/UI-KIT.md, `src/client/ui/UiKit.luau`) unless the front-end design owner adds a new one.
4. Use the best tool for each asset, connected to the agent where that's safe:
   - Load the matching skills from the list in AGENTS.md ("Skills: use them whenever the task fits") before you build: `/lihfolk:assets` first for props, materials, skies, animations and VFX textures (reuse a pack piece if it fits Art Direction), `roblox-map-builder` for maps and arenas, `lihfolk-stud-voxel` for stud creatures and props, `folk-stud-ui` with the UI kit for menus, `lihfolk:lihfolk-vfx` for VFX, `lihfolk:lihfolk-sfx` for sound. Use these skills' modules only as reference: never let a skill install its own code into `src/`; kit code comes from `third_party/rmp-kit/` through its own issue (#146). Write in the PR which skills you used for each part.
   - First choice for simple objects: Roblox Studio MCP's own tools (generate_mesh, generate_texture, generate_material, generate_animation, screen_capture, video_capture). insert_asset (Creator Store / Toolbox) only for scriptless assets with a licence that allows use: check for scripts before keeping one (docs/AGENT-SETUP.md: no Toolbox models with scripts), and ask the owner before shipping it.
   - Other tools (for example ElevenLabs for voice and sound effects, Blender, Figma) only after checking `Research/AI-Pipeline/Claude Code Plugins Verified.md`, which holds the current verdict for each. Use only official connectors from the tool's maker, except Blender MCP (a community project) under the #132 rules below. If a tool isn't listed there, check its source, permissions and known vulnerabilities, add a verdict to that note, and ask the owner before connecting it.
   - Studio or Blender (#132): pick by the object's complexity. Simple objects made from basic shapes (blocks, platforms, walls, ramps, crates, arena layout, filler) use Studio MCP. Complex ones (swords, a detailed house, characters, mascots, faces, curved shapes, moving parts, anything needing UVs or a rig, close-up hero props) use Blender MCP. If it can be built cleanly from basic parts, use Studio. Write which tool you used for each object and why in the PR.
   - Blender MCP only with every layer on: (1) safe mode, `BLENDER_MCP_SAFE_MODE=1` in its server config (it blocks shell, network and direct file access, but not Blender's own save, open, import and export, and it checks only `execute_blender_code`); (2) a fresh reviewer subagent that sees only the script and the request checks what it does; (3) show the person the script and the review and run it only after their yes, with `execute_blender_code` left on "ask" in permissions, never "always allow"; (4) no Poly Haven, Sketchfab or Hyper3D integrations and no web browsing or outside files in that session; (5) telemetry off with `DISABLE_TELEMETRY=true` in its server config (the default still sends an anonymous usage record), "Allow Remote Connections" off, a pinned commit of `ahujasid/mcp-for-blender` (renamed from `blender-mcp`), Blender closed when not in use, and a separate user account on the computer (macOS or Windows) with no access to the repos, `.env` or the Open Cloud key. While Blender runs, its add-on port has no password, so any program on the machine can skip layers 1 to 3; the separate account is what limits that. Batch steps into fewer, larger scripts so each approval gets read.
   - Never download plugins, skill packs, vaults or asset packs from Discord, Google Drive or link-in-bio pages.
5. Prove it with captures. Before asking for review, add before and after screenshots or a short recording of the result in Studio (phone emulator and PC) to the PR, and check it against the personas: readable with sound off (Zoey), cheap on low-end mobile (Kai), clean in clips (TTV_ragdollgremlin).
6. Write what you learned back to the vault: the references, the tool used, what worked and what didn't.
```

### Code issue prompt template

```text
You are the agent working on issue #<issue number> in waleedA13/ragdoll-meme-party.

Before you start:
1. Read HANDOFF.md, AGENTS.md and docs/CI.md and follow them.
2. Read the team's Obsidian vault (waleedA13/rmp-vault, cloned next to this repo): `git pull --rebase` it, search it for this issue's topic, read every matching note and follow their [[links]] one level out. Tell the person you're working for which notes you read and what they change.
3. Load every skill from AGENTS.md ("Skills: use them whenever the task fits") that matches this task, for example `lihfolk:roblox-secure-remotes` for remotes or `lihfolk:roblox-datastore-safety` for saving. Run `/lihfolk:audit` on your Luau before asking for review.
4. Check that the issues this depends on are closed: <#numbers, or none>. If any are open, stop and say which.
5. Run `gh pr list`. If an open PR touches the same files, stop and ask.
6. Claim it: assign this issue to the person you're working for, run `git switch main` and `git pull --ff-only`, create branch `<feat|fix|round|art|docs|chore>/<short-name>` from that up-to-date main, and open a draft PR titled "[I-<issue number>] <type>: <summary>" whose description says "Closes #<issue number>". Right after opening it, check the issue's labels still match the work and fix any that changed (docs/ISSUES.md, "Keeping labels up to date").

Task:
1. <step>
2. <step>

Rules:
- Test-first: write the failing spec, run `jest-roblox <spec file>` and confirm it fails for the right reason, write the smallest code that passes, then refactor. <what can and can't be tested inside Roblox's test runs>
- Stay inside these files: <files or Studio folders>. If you need to change anything else, ask first, or keep it in its own small PR.
- The server validates everything the client sends. Original or licensed assets only (third_party/LICENSES.md).
- Never commit secrets, never push to main, never merge.
- Before every push: `git fetch origin`, merge the branch your PR targets (`git merge origin/main`, or `git merge origin/<branch below>` if stacked), fix any conflicts locally and re-run the checks. Merge, never rebase or force-push (HANDOFF §1 rule 11).
- No co-author trailers, "generated by" footers or tool attribution of any kind in commits, PRs, issues, code or docs.

Before asking for review:
1. Run `git fetch origin` and merge the branch your PR targets (`git merge origin/main`, or `git merge origin/<branch below>` if stacked), fixing any conflicts locally. Then run `stylua src tests tools jest.config.luau`, `selene src tests tools`, `rojo build -o build.rbxl` and `jest-roblox`. All must pass.
2. Check the change against docs/PERSONAS.md ("Before calling work done") and fill in the PR's Personas section. Say in the PR which vault notes you read and which skills you used.
3. Update HANDOFF.md in the same PR: §3 (move this to Done, add new Known issues), §7 if you made a decision, §4 and §5 if commands or folders changed. Update AGENTS.md if the check commands changed.
4. Show the commit message to the person you're working for and wait for their OK before committing.
5. Add what you learned to the vault: `git pull --rebase` it again, add a playtest note in Playtests/, a rule in Design/, or a line in an existing note, with author: agent, then commit and push. Link the note in the PR. If review or a playtest teaches you more, update the note.
6. Mark the PR ready, request a review from the other teammate, and add a PR comment listing what the reviewer should check by hand (playtest steps, open questions).
7. Tell the person you're working for: once this PR merges, remove `status: blocked` from any issue that lists #<issue number> under "Depends on" and now has all its dependencies closed.

Done when:
- <result>
```

### Owner issue prompt template

```text
You are the agent helping the owner (waleedA13) with issue #<issue number> in waleedA13/ragdoll-meme-party.
The owner does every step that needs their account, money, ID, a password or a one-time code. You guide, check and record.

1. Read AGENTS.md and HANDOFF.md first and follow them. Keep the players in docs/PERSONAS.md in mind for any choice that affects them.
2. Read the team's Obsidian vault (waleedA13/rmp-vault, cloned next to this repo): `git pull --rebase` it, search it for this issue's topic, read every matching note and follow their [[links]] one level out. Tell the owner which notes you read and what they change.
3. Check that the issues this depends on are closed: <#numbers, or none>. If any are open, stop and say which.
4. Walk the owner through the steps below one at a time (in the browser if you have one). Never type passwords, codes, payment or ID details, never buy anything, and never accept terms or consent screens for them. Stop and let them do those parts.
5. After each step, check the result yourself (screenshot, page text or API) and say what you saw.
6. When everything is done, post the results as a comment on this issue: names and IDs only, never keys, tokens or webhook URLs.
7. Open a small docs PR, in this order:
   a. Run `git switch main` and `git pull --ff-only`, then create branch `docs/handoff-<short-name>`.
   b. Update HANDOFF.md §3 (move this to Done, note what it unblocks) and §7 if a decision was made.
   c. Add what you learned to the vault: `git pull --rebase` it again, add a line in an existing note or a new note in Design/ or Research/, with author: agent, then commit and push.
   d. Show the owner the commit message, wait for their OK, then commit.
   e. Run `git fetch origin` and `git merge origin/main` into the branch, fix any conflicts locally, then push. Do this before every push (HANDOFF §1 rule 11).
   f. Open the PR titled "[I-<issue number>] docs: <summary>" and link the vault note in it. Right after opening it, fix this issue's labels if the work changed.
   g. Request a review from the other teammate, add a PR comment if there's anything they should check, and never merge it yourself.
   h. Once it closes, remove `status: blocked` from issues whose dependencies are now all closed.
8. No co-author trailers, "generated by" footers or tool attribution of any kind in commits, PRs, issues, code or docs.

Steps:
1. <step>
2. <step>

Done when:
- <result>
```
