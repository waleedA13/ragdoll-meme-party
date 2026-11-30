#!/usr/bin/env bash
# Agent hook (#107): make sure the Obsidian app is running before agent work starts.
# The team vault syncs through the Obsidian Git plugin, which only pulls and pushes while
# Obsidian is open. Runs on session start and on every prompt (see .claude/settings.json).
#
# Obsidian running      -> prints nothing.
# Obsidian not running  -> opens it in the background, waits up to 10 s, then prints a hook
#                          result telling the person and the agent what happened.
# Works on macOS, on Windows through Git Bash (the shell the agent uses there) and in WSL.
# Never blocks the prompt.

input=$(cat 2>/dev/null)
event=$(printf '%s' "$input" | grep -o '"hook_event_name" *: *"[A-Za-z]*"' | grep -o '[A-Za-z]*"$' | tr -d '"')
[ -n "$event" ] || event="UserPromptSubmit"

os=$(uname -s 2>/dev/null)
case "$os" in
MINGW* | MSYS* | CYGWIN*) platform=windows ;;
Darwin) platform=mac ;;
*) if grep -qi microsoft /proc/version 2>/dev/null; then platform=windows; else platform=linux; fi ;; # WSL counts as Windows
esac

# Git Bash rewrites arguments that look like paths (/FI, /c). Turn that off for the Windows tools.
export MSYS_NO_PATHCONV=1

is_running() {
	case "$platform" in
	mac) pgrep -xq Obsidian ;;
	windows) tasklist.exe /FO CSV /NH /FI "IMAGENAME eq Obsidian.exe" 2>/dev/null | grep -qi '"obsidian.exe"' ;;
	*) pgrep -if "obsidian" >/dev/null ;;
	esac
}

launch() {
	case "$platform" in
	mac) open -g -a Obsidian >/dev/null 2>&1 ;;
	windows)
		# Default per-user install path first, then the obsidian:// link the installer registers.
		# PowerShell ships with every Windows and is reachable from Git Bash and WSL.
		powershell.exe -NoProfile -NonInteractive -Command '$p = Join-Path $env:LOCALAPPDATA "Programs\Obsidian\Obsidian.exe"; if (Test-Path $p) { Start-Process $p } else { Start-Process "obsidian://open" }' >/dev/null 2>&1
		;;
	*) (xdg-open "obsidian://open" >/dev/null 2>&1 &) ;;
	esac
}

# Prints a hook result: a line for the person and context for the agent.
report() {
	printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"%s","additionalContext":"%s"}}\n' "$1" "$event" "$2"
}

is_running && exit 0

launch
for _ in 1 2 3 4 5 6 7 8 9 10; do
	if is_running; then
		report "Obsidian was closed, so it was opened. Keep it open while you work so the vault keeps syncing." \
			"Obsidian was not running when this prompt arrived; the hook opened it. Before reading vault notes, run git pull --rebase in the vault (Obsidian Git also pulls on start). Tell the person in one line that Obsidian was opened."
		exit 0
	fi
	sleep 1
done

report "Obsidian is not running and could not be opened. Open it (with the rmp-vault vault) before working." \
	"Obsidian is not running and the hook could not start it, so the team vault is not syncing. Before doing anything else, tell the person to open Obsidian with the rmp-vault vault, and wait for them to confirm."
exit 0
