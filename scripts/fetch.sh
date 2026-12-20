#!/usr/bin/env bash
# Pull the one amd64 layer with the public GHCR API. No Docker daemon required.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=upstream.lock
source upstream.lock
mkdir -p .cache
base=https://ghcr.io/v2/trycua/linux
fetch=(curl -fsSL --proto '=https' --retry 4 --connect-timeout 30)
token=$("${fetch[@]}" 'https://ghcr.io/token?service=ghcr.io&scope=repository:trycua/linux:pull' | jq -er .token)
get() { "${fetch[@]}" -H "Authorization: Bearer $token" "$@"; }
accept='Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json'
if [[ ${1:-} == --check ]]; then
    latest=$(get -H "$accept" "$base/manifests/24.04-disk" | jq -er '.manifests[] | select(.platform.architecture=="amd64" and .platform.os=="linux") | .digest')
    printf 'Locked  sha256:%s\nCurrent %s\n' "$MANIFEST" "$latest"
    [[ $latest == "sha256:$MANIFEST" ]] || echo "An upstream update is available."
    exit 0
fi
get -H "$accept" "$base/manifests/sha256:$MANIFEST" -o .cache/manifest.json
echo "$MANIFEST  .cache/manifest.json" | sha256sum -c -
jq -e --arg digest "sha256:$LAYER" '.layers | length==1 and .[0].digest==$digest' .cache/manifest.json >/dev/null
file=".cache/$LAYER.tar.gz"
if ! echo "$LAYER  $file" | sha256sum -c --status 2>/dev/null; then
    get "$base/blobs/sha256:$LAYER" -o "$file.part"
    echo "$LAYER  $file.part" | sha256sum -c -
    mv "$file.part" "$file"
fi
mkdir -p build
tar -xOzf "$file" disk/disk.img > build/base.qcow2
qemu-img check -f qcow2 build/base.qcow2
qemu-img info -f qcow2 --output=json build/base.qcow2 | jq -e '."virtual-size" == 21474836480 and (has("backing-filename")|not)' >/dev/null
