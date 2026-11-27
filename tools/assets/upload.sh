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
case "$group_id" in
	'' | *[!0-9]*) echo "ROBLOX_GROUP_ID in .env must be the Group's numeric ID." >&2; exit 1 ;;
esac

# Headers come from stdin (-H @-) so the key stays off the command line.
api() {
	env_get ROBLOX_ASSETS_API_KEY | sed 's/^/x-api-key: /' | curl -sS -H @- "$@"
}

# The Assets API needs the right content type; curl only guesses a few (it sends .mp3 or .fbx as octet-stream).
extension="$(printf '%s' "${file##*.}" | tr '[:upper:]' '[:lower:]')"
case "$asset_type:$extension" in
	Decal:png) content_type="image/png" ;;
	Decal:jpg | Decal:jpeg) content_type="image/jpeg" ;;
	Decal:bmp) content_type="image/bmp" ;;
	Decal:tga) content_type="image/tga" ;;
	Audio:mp3) content_type="audio/mpeg" ;;
	Audio:ogg) content_type="audio/ogg" ;;
	Audio:wav) content_type="audio/wav" ;;
	Audio:flac) content_type="audio/flac" ;;
	Model:fbx) content_type="model/fbx" ;;
	Model:glb) content_type="model/gltf-binary" ;;
	# .gltf is left out on purpose: it usually points to separate .bin and texture files that a single upload can't carry.
	*)
		echo "Unsupported asset type and file extension: $asset_type with .$extension" >&2
		echo "Decal: png, jpg, bmp, tga. Audio: mp3, ogg, wav, flac. Model: fbx, glb (export .gltf as .glb)." >&2
		exit 1
		;;
esac

# Checked here, not inside json_string: an exit inside $( ) would only leave the subshell.
# grep reads line by line and never sees the newline itself, so newlines are checked separately.
if [[ "$name$description" == *$'\n'* ]] || printf '%s%s' "$name" "$description" | LC_ALL=C grep -q '[[:cntrl:]]'; then
	echo "Name and description must be a single line without tabs or other control characters." >&2
	exit 1
fi

# json_string VALUE: escapes \ and " for a JSON string (control characters are refused above).
json_string() {
	local s="${1//\\/\\\\}"
	printf '%s' "${s//\"/\\\"}"
}

case "$file" in
	*\"*) echo "The file path must not contain a double quote: $file" >&2; exit 1 ;;
esac

request="$(printf '{"assetType":"%s","displayName":"%s","description":"%s","creationContext":{"creator":{"groupId":"%s"}}}' \
	"$asset_type" "$(json_string "$name")" "$(json_string "$description")" "$group_id")"

echo "Uploading $file as a $asset_type ($content_type) for group $group_id..."
# --form-string sends the request as plain text, so ; or @ in a name isn't read as a curl option.
created="$(api -X POST "https://apis.roblox.com/assets/v1/assets" \
	--form-string "request=$request" -F "fileContent=@\"$file\";type=$content_type")"

operation="$(printf '%s' "$created" | grep -o '"path":"[^"]*"' | head -n 1 | cut -d'"' -f4 || true)"
if [ -z "$operation" ]; then
	echo "Upload was not accepted. Response:" >&2
	printf '%s\n' "$created" >&2
	exit 1
fi

# Poll the long-running operation until it's done (about 2 minutes at most; audio and models can be slow).
done_flag=false
for _ in $(seq 1 40); do
	# A failed poll (network blip) shouldn't stop the script before the "don't upload again" message below.
	result="$(api "https://apis.roblox.com/assets/v1/$operation")" || result=""
	if printf '%s' "$result" | grep -q '"done":true'; then
		done_flag=true
		break
	fi
	sleep 3
done

if [ "$done_flag" != true ]; then
	echo "The upload is still processing, so it may still finish. Don't upload the file again yet." >&2
	echo "Operation: $operation (check it later with GET https://apis.roblox.com/assets/v1/$operation)" >&2
	exit 1
fi

asset_id="$(printf '%s' "$result" | grep -o '"assetId":"[0-9]*"' | head -n 1 | cut -d'"' -f4 || true)"
if [ -z "$asset_id" ]; then
	echo "Upload finished without an asset ID. Last response:" >&2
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
