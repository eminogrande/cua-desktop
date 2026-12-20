#!/usr/bin/env bash
# Private mount namespace. Only touch a loop device created for this build.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $EUID == 0 && -f build/desktop.raw ]]
dev=$(losetup --find --show --partscan build/desktop.raw)
root=$(mktemp -d)
cleanup() {
    if mountpoint -q "$root"; then umount -R "$root"; fi
    rmdir "$root"
    losetup -d "$dev"
}
trap cleanup EXIT
for _ in {1..50}; do [[ -b ${dev}p3 ]] && break; sleep .1; done
[[ $(blkid -o value -s LABEL "${dev}p3") == cloudimg-rootfs ]]
[[ $(blkid -o value -s LABEL "${dev}p2") == UEFI ]]
mount -o discard "${dev}p3" "$root"
mount -o ro "${dev}p2" "$root/boot/efi"
for d in dev sys proc; do mount --rbind "/$d" "$root/$d"; mount --make-rslave "$root/$d"; done
mount -t tmpfs tmpfs "$root/run"
rm -f "$root/etc/resolv.conf"
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d"
chmod 755 "$root/usr/sbin/policy-rc.d"
cp -r scripts overlay upstream.lock "$root/run/"
chroot "$root" /usr/bin/env -i HOME=/root LANG=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    bash /run/scripts/provision.sh
rm -f "$root/usr/sbin/policy-rc.d" "$root/etc/resolv.conf"
ln -s ../run/systemd/resolve/stub-resolv.conf "$root/etc/resolv.conf"
cp "$root/usr/local/share/cua-desktop/packages.tsv" build/packages.tsv
fstrim "$root" || echo 'Trim unavailable. Output may be larger.'
