#!/usr/bin/env bash
# Agent hook (#124): on session start, check that this machine finished docs/ONBOARDING.md.
# Runs once per session (see .claude/settings.json), next to check-obsidian.sh.
#
# Everything set up  -> prints nothing.
# Something missing  -> prints a hook result that lists what's missing and tells the agent
#                       to offer /onboard (.claude/commands/onboard.md).
# Only reads files and PATH: installs nothing, needs no network, never blocks the session.
# Works on macOS, on Windows through Git Bash, in WSL and on Linux.

cat >/dev/null 2>&1 # the hook input isn't needed

repo=$(cd "$(dirname "$0")/../.." 2>/dev/null && pwd)
# In a git worktree (.claude/worktrees/<name>/), the vault sits next to the main clone, not the worktree.
main=$repo
common=$(git -C "$repo" rev-parse --git-common-dir 2>/dev/null) && main=$(cd "$repo" && cd "$common/.." 2>/dev/null && pwd) || main=$repo
home=${HOME:-}
missing=""

add() { missing="${missing:+$missing; }$1"; }

has_tool() { command -v "$1" >/dev/null 2>&1; }

# Tools from ONBOARDING part 2.
has_tool git || add "git (part 2)"
if has_tool git; then
	git lfs version >/dev/null 2>&1 || add "Git LFS: on a Mac brew install git-lfs, then git lfs install (part 2)"
fi
has_tool gh || add "GitHub CLI gh (part 2)"
has_tool rojo || add "the pinned toolchain: rokit install (part 3)"

# The vault clone next to this repo (part 4).
[ -d "$main/../rmp-vault/.git" ] || add "the vault clone next to your main clone of this repo: gh repo clone waleedA13/rmp-vault, run from the folder that holds ragdoll-meme-party (part 4)"

# Required core plugins and skills (part 5.3).
plugins="$home/.claude/plugins/installed_plugins.json"
grep -q '"superpowers@' "$plugins" 2>/dev/null || add "the superpowers plugin (part 5.3, required core)"
grep -q '"roblox-skills@' "$plugins" 2>/dev/null || add "the roblox-skills plugin (part 5.3, required core)"
if [ ! -f "$home/.claude/skills/game-superpowers/SKILL.md" ] && [ ! -f "$home/.agents/skills/game-superpowers/SKILL.md" ]; then
	add "the game-superpowers skill (part 5.3, required core)"
fi
[ -f "$home/.claude/skills/folk-stud-ui/SKILL.md" ] || add "the folk-stud-ui skill: copy rmp-vault/Agent-Skills/folk-stud-ui to ~/.claude/skills/ (part 5.3, required core, #147)"
for skill in roblox-map-builder lihfolk-stud-voxel; do
	[ -f "$home/.claude/skills/$skill/SKILL.md" ] || add "the $skill skill: your own copy from its author, unzipped to ~/.claude/skills/$skill/ (part 5.3, required core, #150)"
done

# Local keys must stay out of Git (part 1.2).
if [ -f "$repo/.env" ] && has_tool git; then
	git -C "$repo" check-ignore -q .env 2>/dev/null || add ".env is not ignored by Git: tell the owner before committing anything"
fi

[ -z "$missing" ] && exit 0

printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
	"Setup isn't finished on this machine. Missing: $missing. Type /onboard to finish it (docs/ONBOARDING.md)." \
	"This machine has not finished docs/ONBOARDING.md. Missing: $missing. At the start of your first reply, tell the person in one or two lines what is missing and suggest they type /onboard, which walks them through only the unfinished steps. Never type passwords, codes or keys for them."
exit 0
