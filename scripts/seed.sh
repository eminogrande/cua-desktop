#!/usr/bin/env bash
# Make a separate NoCloud seed so the disk never contains an owner's key.
set -euo pipefail
if [[ $# != 2 || ! -f $1 || -e $2 ]]; then
    echo "Usage: $0 /path/to/public-key.pub new-seed.iso" >&2; exit 2
fi
ssh-keygen -l -f "$1" >/dev/null
read -r kind data _ <"$1"
[[ $kind =~ ^(ssh-|ecdsa-|sk-)[a-zA-Z0-9@.-]+$ && $data =~ ^[a-zA-Z0-9+/]+=*$ ]] || exit 1
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
printf 'instance-id: cua-%s\nlocal-hostname: cua-desktop\n' "$(cat /proc/sys/kernel/random/uuid)" >"$temp/meta-data"
printf '#cloud-config\nssh_authorized_keys:\n  - %s %s\n' "$kind" "$data" >"$temp/user-data"
genisoimage -quiet -output "$2" -volid cidata -joliet -rock "$temp/user-data" "$temp/meta-data"
