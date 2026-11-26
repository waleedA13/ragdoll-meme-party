# GitHub Repo Setup: Ragdoll Meme Party

The project is already set up locally, with Git initialized and all files staged. This guide covers creating the GitHub repo and connecting the team.

## Ownership

**The project owner (team lead) creates, hosts and controls everything shared:** the GitHub repo, the Roblox Group and games, Discord, social accounts, API keys and revenue. Developers are invited in with only the access they need to do their work. Nobody else creates a shared account or repo under their own name.

| | Owner (team lead) | Developers |
|---|---|---|
| GitHub repo | **Owns it** (Admin) | Invited as collaborators (**Write**) |
| Repo settings, branch rules, deleting, transferring | ✅ | ❌ |
| Push branches, open and review pull requests | ✅ | ✅ |
| Merge into `main` | ✅ (or approves who can) | Only through an approved pull request |

**Who does what in this guide:**
- **Part A:** the **owner** creates the repo and invites the team.
- **Part B:** the developer who has the starter project folder pushes it **into the owner's repo**. The repo still belongs to the owner. The developer is only uploading the starting code.
- **Part C:** every other developer.

---

## Part A: The owner creates the repo (about 5 minutes)

### A1. Create the repo
1. Go to <https://github.com/new>.
2. **Owner:** your own account, or a GitHub Organization **that you own**.
3. **Repository name:** `ragdoll-meme-party`
4. **Visibility:** **Private**, so copycats can't see the code.
5. **Leave all boxes unticked:** no README, no .gitignore, no license. The project already has these, and an empty repo avoids a merge conflict on the first push.
6. Click **Create repository**.

### A2. Invite the team
Repo → **Settings** → **Collaborators** → **Add people**. Invite each developer by GitHub username. Each developer must **accept the email invite** before they can push.

- **Give developers Write access, never Admin.** Admin lets someone change settings, remove people or delete the repo. Only the owner should have it.
- On a personal account, every collaborator automatically gets Write access, which is fine for developers.
- If you want finer roles later (e.g. artists who can only open PRs), create a free **GitHub Organization that you own** and move the repo there (Settings → Transfer). You stay the owner.

### A3. Protect `main`
Do this after Part B, once the first push is done.

Repo → **Settings** → **Branches** (or **Rules → Rulesets**) → **Add rule** for branch `main`:
- ✅ Require a pull request before merging, with **1 approval**.
- ✅ Require status checks to pass, and select **`Format, lint, types, build`**, **`Secret and backdoor scan`** and **`Unit + integration tests (Roblox)`** (they appear after CI has run once).
- ✅ Block force pushes.

> Branch protection on **private** repos needs a paid plan (GitHub Pro or Team) on personal accounts.

**Our team's decision: A3 is skipped** (free plan, private repo). These two rules replace it:
1. **Never push to `main`** after the first upload. Always use a branch and a pull request.
2. **Don't merge a PR** until CI is green **and** the other person has approved it.

### A4. Turn on the helpful extras
- **Settings → General → Pull Requests:** tick **Allow merge commits** only, with the default message set to **Pull request title and description**. Untick squash merging and rebase merging. Tick **Automatically delete head branches**.
- **Task board:** we use Issues with labels and milestones instead of a Projects board. See [ISSUES.md](ISSUES.md).
- **Discord notifications:** in your Discord server go to Channel → Edit → Integrations → **Webhooks** → New → copy the URL. Then in GitHub go to repo → Settings → **Webhooks** → Add webhook. Paste the URL **with `/github` added to the end**, set content type to `application/json`, and pick "Pull requests, Pushes, Issues".

---

## Part B: The developer uploads the starter project into the owner's repo

Do this **only after** the owner has finished A1 and A2 and you've accepted the invite. You're pushing into **the owner's** repo, not creating your own. Don't create a repo on your account.

Run these commands in a terminal inside the `ragdoll-meme-party` folder.

### B1. Set your Git identity (once per computer)
Use your GitHub **noreply** email so your personal email isn't published in commit history. You'll find it at GitHub → Settings → **Emails** ("Keep my email addresses private").
```powershell
git config --global user.name "Your Name"
```
```powershell
git config --global user.email "12345678+yourname@users.noreply.github.com"
```

### B2. Log in to GitHub
```powershell
gh auth login
```
Pick **GitHub.com → HTTPS → Login with a web browser**, and finish the login in the browser.

### B3. Make the first commit and push
Replace `OWNER` with the repo owner's GitHub username.
```powershell
git commit -m "chore: initial project scaffold"
```
```powershell
git remote add origin https://github.com/OWNER/ragdoll-meme-party.git
```
```powershell
git push -u origin main
```
Open the repo's **Actions** tab. The **CI** run should go green within a couple of minutes. Then **tell the owner** it's green. From then on, everyone (including you) works on branches and pull requests, not directly on `main`.

---

## Part C: Every other developer

1. Accept the owner's GitHub invite (check your email).
2. Install the tools (Windows):
   ```powershell
   winget install --id Git.Git -e
   ```
   ```powershell
   winget install --id GitHub.cli -e
   ```
   ```powershell
   winget install --id Microsoft.VisualStudioCode -e
   ```
   ```powershell
   winget install --id Rojo.Rokit -e
   ```
   Close and reopen the terminal, then:
   ```powershell
   rokit self-install
   ```
3. Log in and clone:
   ```powershell
   gh auth login
   ```
   ```powershell
   gh repo clone OWNER/ragdoll-meme-party
   ```
4. Set up the project:
   ```powershell
   cd ragdoll-meme-party
   ```
   ```powershell
   rokit install
   ```
   ```powershell
   wally install
   ```
   ```powershell
   git lfs install
   ```
5. Open the folder in VS Code and click **Install** on the recommended extensions popup.
6. Install the Rojo Studio plugin:
   ```powershell
   rojo plugin install
   ```

Then follow the **Daily workflow** in the [README](../README.md).

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `rokit`/`rojo` "not recognized" | Close and reopen the terminal. If it still fails, run `rokit self-install` again. |
| Push rejected: "permission denied" | You haven't accepted the collaborator invite, or `gh auth login` used a different account. |
| Push rejected: "updates were rejected" | The repo was created with a README. Run `git pull origin main --allow-unrelated-histories`, then push again. |
| CI fails on "setup-rokit" | Check the action's latest version at <https://github.com/CompeyDev/setup-rokit> and update the version in `.github/workflows/ci.yml`. |
| Studio edits to scripts disappear | Expected: Rojo overwrites synced scripts. Edit code in VS Code only. |
