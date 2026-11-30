#!/usr/bin/env bash
# Agent hook (#107): make sure the Obsidian app is running before agent work starts.
# The team vault syncs through the Obsidian Git plugin, which only pulls and pushes while
# Obsidian is open. Runs on session start and on every prompt (see .claude/settings.json).
#
# Obsidian running      -> prints nothing.
# Obsidian not running  -> opens it in the background, waits up to 10 s, then prints a hook
#                          result telling the person and the agent what happened.
# Works on macOS and on Windows through Git Bash. Never blocks the prompt.

input=$(cat 2>/dev/null)
event=$(printf '%s' "$input" | grep -o '"hook_event_name" *: *"[A-Za-z]*"' | grep -o '[A-Za-z]*"$' | tr -d '"')
[ -n "$event" ] || event="UserPromptSubmit"

os=$(uname -s 2>/dev/null)

is_running() {
	case "$os" in
	Darwin) pgrep -xq Obsidian ;;
	MINGW* | MSYS* | CYGWIN*) tasklist.exe //FI "IMAGENAME eq Obsidian.exe" 2>/dev/null | grep -qi "obsidian.exe" ;;
	*) pgrep -if "obsidian" >/dev/null ;;
	esac
}

launch() {
	case "$os" in
	Darwin) open -g -a Obsidian >/dev/null 2>&1 ;;
	MINGW* | MSYS* | CYGWIN*) cmd.exe //c start "" "obsidian://open" >/dev/null 2>&1 ;;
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
