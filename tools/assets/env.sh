#!/usr/bin/env bash
# Reads local settings from the repo's .env without executing it, and never prints secret values.
# Sourced by the other scripts in tools/assets. Works in bash on macOS/Linux and in Git Bash on Windows.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ENV_FILE="$REPO_ROOT/.env"

# env_get NAME: prints the value of NAME from .env (empty if missing). Accepts `export NAME=...`,
# a trailing CR, spaces around the value, surrounding quotes, and a ` # comment` after an unquoted value.
env_get() {
	[ -f "$ENV_FILE" ] || return 0
	local line
	line="$(grep -E "^[[:space:]]*(export[[:space:]]+)?$1[[:space:]]*=" "$ENV_FILE" | tail -n 1 || true)"
	line="${line#*=}"
	line="${line%$'\r'}"
	line="${line#"${line%%[![:space:]]*}"}"
	case "$line" in
		\"*) line="${line#\"}"; line="${line%%\"*}" ;;
		\'*) line="${line#\'}"; line="${line%%\'*}" ;;
		*)
			line="${line%%[[:space:]]#*}"
			line="${line%"${line##*[![:space:]]}"}"
			;;
	esac
	printf '%s' "$line"
}

# require_env NAME: exits with a clear message if NAME is empty. Never shows the value.
require_env() {
	if [ -z "$(env_get "$1")" ]; then
		echo "Missing $1 in $ENV_FILE. Copy .env.example to .env and fill it in (docs/AGENT-SETUP.md, step 6)." >&2
		exit 1
	fi
}
