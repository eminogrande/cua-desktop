#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -m) == x86_64 && $EUID != 0 ]] || { echo "Use a regular account with sudo on amd64."; exit 1; }
mkdir -p build dist
exec 9>build/lock
flock -n 9 || { echo 'Build already running.'; exit 1; }
bash scripts/fetch.sh
qemu-img convert -f qcow2 -O raw build/base.qcow2 build/desktop.raw
rm build/base.qcow2
sudo unshare --mount --propagation private bash scripts/mount.sh
image=cua-desktop-24.04-amd64
qemu-img convert -f raw -O qcow2 -c build/desktop.raw "build/$image.qcow2"
qemu-img check "build/$image.qcow2"
qemu-img compare -f raw -F qcow2 build/desktop.raw "build/$image.qcow2"
zstd -T2 -5 -f -o "build/$image.raw.zst" build/desktop.raw
zstd -dc "build/$image.raw.zst" | cmp - build/desktop.raw
rm build/desktop.raw
mv "build/$image.qcow2" "build/$image.raw.zst" dist/
cp upstream.lock build/packages.tsv dist/
(cd dist && sha256sum "$image".{qcow2,raw.zst} packages.tsv upstream.lock > SHA256SUMS)
