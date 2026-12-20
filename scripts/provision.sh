#!/bin/bash
# Runs only within the mounted offline disk, with build input under /run.
set -euo pipefail
[[ -d /run/overlay && -f /etc/cua-image/variant ]]
export LC_ALL=C
share=/usr/local/share/cua-desktop
install -d "$share"
packages() { dpkg-query -W -f='${binary:Package}\t${Version}\n' | sort; }
packages >"$share/upstream.tsv"
bash /run/scripts/customize.sh
bash /run/scripts/apply.sh /run
install -d /etc/cua-desktop /etc/X11/xorg.conf.d /etc/lightdm/lightdm.conf.d /etc/pipewire/pipewire.conf.d
echo auto >/etc/cua-desktop/mode
ln -sfn /run/cua-xorg.conf /etc/X11/xorg.conf.d/10-cua.conf
ln -sfn /run/cua-lightdm.conf /etc/lightdm/lightdm.conf.d/90-cua.conf
ln -sfn /run/cua-audio.conf /etc/pipewire/pipewire.conf.d/10-cua-virtual-devices.conf
systemctl enable cua-mode.service tailscaled.service
# Never start the original container-only desktop in parallel with LightDM.
for svc in cua-desktop cua-audio cua-volume-helper cua-env-token-sync cua-spacesd; do
    systemctl mask "$svc.service"
done
[[ -x /usr/local/bin/cua-spacesd && -x /usr/bin/tigervncpasswd && -x /usr/bin/xfconf-query ]]
[[ -x /home/cua/.local/bin/cua-driver && -x /usr/bin/xfce4-session ]]
[[ -e /usr/share/xsessions/xfce.desktop && -e /usr/share/novnc/vnc.html ]]
[[ -s /boot/vmlinuz && -s /boot/initrd.img && ! -s /etc/machine-id ]]
[[ $(passwd -S cua | awk '{print $2}') == L ]]
[[ ! -s /home/cua/.ssh/authorized_keys && ! -s /etc/cua/env-token ]]
packages >"$share/packages.tsv"
