#!/usr/bin/env bash
# Shows what your asset upload key can do, without uploading anything.
# Calls Open Cloud's API key introspect endpoint and prints the key's name, owner, scopes and IP check.
# The key is read from .env and sent to curl through stdin, so it never appears in a command line or the output.
#
# Usage (repo root):  bash tools/assets/check-key.sh
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"

require_env ROBLOX_ASSETS_API_KEY

key="$(env_get ROBLOX_ASSETS_API_KEY)"
response="$(printf '{"apiKey":"%s"}' "$key" | curl -sS -X POST "https://apis.roblox.com/api-keys/v1/introspect" \
	-H "Content-Type: application/json" --data-binary @-)"
unset key

# The response describes the key (name, owner, scopes); it does not contain the key itself.
printf '%s\n' "$response"
