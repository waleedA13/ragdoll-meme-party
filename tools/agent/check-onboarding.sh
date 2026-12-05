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
# folk-stud-ui came from Discord and is allowed only as the audited copy (#147): compare hashes.
# The hash covers every file's path and contents, ignoring CR characters and .DS_Store/desktop.ini,
# plus build output and caches the skills write into their own folder (out_*, out, __pycache__, .cache, *.pyc).
folk_audited=7fbe217faa93c258fdd064f39c702559ef39bb7719d504d18119aef5dc049f4d
sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -c1-64; }
# Reads file paths on stdin and prints "<path> <sha256 of its contents without CR>" for each.
# One perl process (Digest::SHA, shipped with macOS, Linux and Git for Windows) instead of two
# processes per file keeps the check fast; the output, and so every pinned hash, is the same.
file_digests() {
	if perl -MDigest::SHA -e 1 >/dev/null 2>&1; then
		perl -MDigest::SHA=sha256_hex -ne 'chomp; my $p = $_; my $c = ""; if (open(my $fh, "<:raw", $p)) { local $/; $c = <$fh> // ""; } $c =~ tr/\r//d; print "$p ", sha256_hex($c), "\n";'
	else
		while IFS= read -r f; do
			printf '%s %s\n' "$f" "$(LC_ALL=C tr -d '\r' <"$f" | sha256)"
		done
	fi
}
skill_hash() {
	(cd "$1" 2>/dev/null && find . -type d \( -name '__pycache__' -o -name 'out_*' -o -name out -o -name .cache \) -prune -o -type f ! -name .DS_Store ! -name desktop.ini ! -name '*.pyc' -print | LC_ALL=C sort | file_digests) | sha256
}
folk="$home/.claude/skills/folk-stud-ui"
if [ ! -f "$folk/SKILL.md" ]; then
	add "the folk-stud-ui skill: mkdir -p ~/.claude/skills, then copy rmp-vault/Agent-Skills/folk-stud-ui there (part 5.3, required core, #147)"
elif [ "$(skill_hash "$folk")" != "$folk_audited" ]; then
	add "your ~/.claude/skills/folk-stud-ui differs from the audited copy: don't use it, recopy it from the vault or tell the owner (part 5.3, #147)"
fi
if [ -d "$main/../rmp-vault/Agent-Skills/folk-stud-ui" ] && [ "$(skill_hash "$main/../rmp-vault/Agent-Skills/folk-stud-ui")" != "$folk_audited" ]; then
	add "the vault's Agent-Skills/folk-stud-ui was changed after its audit: don't copy it, tell the owner (part 5.3, #147)"
fi
# The Blender skills came from Discord too and are allowed only as the audited copies (#150).
for pin in roblox-map-builder=32cc5d485a59d794a6dc82cb005a7160fbd5271239ecfeb31cbcef6aa34e22c5 lihfolk-stud-voxel=2cba78006aeef7194cf7cc49ec88e7daa154c2ce81d494c0c3a7080dfa4c9166; do
	skill="${pin%%=*}"
	if [ ! -f "$home/.claude/skills/$skill/SKILL.md" ]; then
		add "the $skill skill: your own copy from its author, unzipped to ~/.claude/skills/$skill/ (part 5.3, required core, #150)"
	elif [ "$(skill_hash "$home/.claude/skills/$skill")" != "${pin#*=}" ]; then
		add "your ~/.claude/skills/$skill differs from the audited copy: don't use it, tell the owner (a new version needs a new audit; part 5.3, #150)"
	fi
done

# The lihfolk plugin (#152): installed from the vault's LihFolk/ copy, never from GitHub, and that
# copy matches the audited one. Its marketplace source is "./", so the whole LihFolk/ folder is the
# installed plugin: hash all of it with skill_hash (one "path digest" line per file, so a moved or
# deleted file always changes the hash).
lih_audited=5c4cf9104a0bda1fe27686cb9d75eb66720f32560ad11b6692c8e9efed72c2aa
grep -q '"lihfolk@' "$plugins" 2>/dev/null || add "the lihfolk plugin: claude plugin marketplace add <folder that holds both repos>/rmp-vault/LihFolk, then claude plugin install lihfolk@lihfolk (part 5.3, required core, #152)"
if grep -qs 'lihfolk-cy/v2-vault' "$home/.claude/plugins/known_marketplaces.json" "$home/.claude/settings.json"; then
	add "a lihfolk marketplace that pulls from GitHub: claude plugin marketplace remove lihfolk, then add it again from rmp-vault/LihFolk (part 5.3, #152)"
fi
lih="$main/../rmp-vault/LihFolk"
if [ -d "$main/../rmp-vault/.git" ]; then
	if [ ! -f "$lih/.claude-plugin/plugin.json" ]; then
		add "the vault's LihFolk/ folder: git pull --rebase in rmp-vault (part 5.3, #152)"
	elif [ "$(skill_hash "$lih")" != "$lih_audited" ]; then
		add "the vault's LihFolk/ plugin files changed after their audit: don't install or update the lihfolk plugin, tell the owner (part 5.3, #152)"
	fi
fi

# The LihFolk Asset Pack (#156): each teammate's own copy from the v2.5.0 release, in LIHFOLK_ASSETS or
# ~/LihFolk-Assets (where the plugin looks). 1.4 GB is too much to hash on every session, so the pin
# covers every entry's path and size, and the full contents of every file except plain media (images,
# GLB, video, audio), which can't hold code: about 15 MB read, half a second on a Mac. Zip extraction
# gives the same bytes on every OS, so contents are hashed as they are. Symlinks are listed with their
# target (the audited pack has none), so an added link always changes the hash.
assets_audited=0c47436b1b55354ad164a819eb65b22f1cafeb8e5d8b5b0ed48e07b59827adc7
asset_hash() {
	(cd "$1" 2>/dev/null && find . ! -type d ! -name .DS_Store ! -name desktop.ini -print | LC_ALL=C sort |
		perl -MDigest::SHA=sha256_hex -ne 'chomp; my $p = $_; if (-l $p) { print "$p link ", readlink($p) // "", "\n"; next; } my $d = "-"; if ($p !~ /\.(png|jpe?g|gif|webp|bmp|tga|glb|mp4|mov|webm|wav|ogg|mp3|flac)$/i) { my $c = ""; if (open(my $fh, "<:raw", $p)) { local $/; $c = <$fh> // ""; } $d = sha256_hex($c); } print "$p ", ((-s $p) || 0), " $d\n";') | sha256
}
assets="${LIHFOLK_ASSETS:-$home/LihFolk-Assets}"
if [ ! -f "$assets/INDEX.md" ]; then
	add "the LihFolk Asset Pack: download the v2.5.0 release zip yourself, check its SHA-256, unzip only 'LihFolk Asset Pack' to ~/LihFolk-Assets (part 5.3, required core, #156)"
elif ! perl -MDigest::SHA -e 1 >/dev/null 2>&1; then
	add "perl with Digest::SHA, needed to check the LihFolk Asset Pack (part 2)"
elif [ "$(asset_hash "$assets")" != "$assets_audited" ]; then
	add "your LihFolk Asset Pack ($assets) differs from the audited copy: don't use it, redo step 3 of the asset pack guide (it removes the old copy first) or tell the owner (part 5.3, #156)"
fi

# Local keys must stay out of Git (part 1.2).
if [ -f "$repo/.env" ] && has_tool git; then
	git -C "$repo" check-ignore -q .env 2>/dev/null || add ".env is not ignored by Git: tell the owner before committing anything"
fi

[ -z "$missing" ] && exit 0

printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
	"Setup isn't finished on this machine. Missing: $missing. Type /onboard to finish it (docs/ONBOARDING.md)." \
	"This machine has not finished docs/ONBOARDING.md. Missing: $missing. At the start of your first reply, tell the person in one or two lines what is missing and suggest they type /onboard, which walks them through only the unfinished steps. Never type passwords, codes or keys for them."
exit 0
