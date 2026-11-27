#!/usr/bin/env bash
# Uploads one original file as a group-owned asset with the Open Cloud Assets API, waits for it,
# then re-reads the asset to confirm it really exists (a key without write access can look like it worked).
# The key is read from .env and passed to curl through stdin, so it never appears in a command line or the output.
#
# Usage (repo root):  bash tools/assets/upload.sh <Decal|Audio|Model> <file> "<display name>" ["<description>"]
# Original assets only (HANDOFF §1.8). Asset types the API doesn't support go through Studio instead.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"

if [ $# -lt 3 ]; then
	echo "Usage: bash tools/assets/upload.sh <Decal|Audio|Model> <file> \"<display name>\" [\"<description>\"]" >&2
	exit 1
fi
asset_type="$1"
file="$2"
name="$3"
description="${4:-}"
[ -f "$file" ] || { echo "No such file: $file" >&2; exit 1; }

require_env ROBLOX_ASSETS_API_KEY
require_env ROBLOX_GROUP_ID
group_id="$(env_get ROBLOX_GROUP_ID)"

# Headers come from stdin (-H @-) so the key stays off the command line.
api() {
	env_get ROBLOX_ASSETS_API_KEY | sed 's/^/x-api-key: /' | curl -sS -H @- "$@"
}

request="$(printf '{"assetType":"%s","displayName":"%s","description":"%s","creationContext":{"creator":{"groupId":"%s"}}}' \
	"$asset_type" "$name" "$description" "$group_id")"

echo "Uploading $file as a $asset_type for group $group_id..."
created="$(api -X POST "https://apis.roblox.com/assets/v1/assets" \
	-F "request=$request" -F "fileContent=@$file")"

operation="$(printf '%s' "$created" | grep -o '"path":"[^"]*"' | head -n 1 | cut -d'"' -f4 || true)"
if [ -z "$operation" ]; then
	echo "Upload was not accepted. Response:" >&2
	printf '%s\n' "$created" >&2
	exit 1
fi

# Poll the long-running operation until it's done (about 30 s at most).
for _ in $(seq 1 15); do
	result="$(api "https://apis.roblox.com/assets/v1/$operation")"
	if printf '%s' "$result" | grep -q '"done":true'; then
		break
	fi
	sleep 2
done

asset_id="$(printf '%s' "$result" | grep -o '"assetId":"[0-9]*"' | head -n 1 | cut -d'"' -f4 || true)"
if [ -z "$asset_id" ]; then
	echo "Upload did not finish with an asset ID. Last response:" >&2
	printf '%s\n' "$result" >&2
	exit 1
fi

# Re-read the asset to confirm it really exists and is owned by the group.
check="$(api "https://apis.roblox.com/assets/v1/assets/$asset_id")"
if printf '%s' "$check" | grep -q "\"groupId\":\"$group_id\""; then
	echo "Uploaded: asset $asset_id, owned by group $group_id. Use rbxassetid://$asset_id"
else
	echo "Asset $asset_id was created, but re-reading it did not show group $group_id as the owner. Response:" >&2
	printf '%s\n' "$check" >&2
	exit 1
fi
