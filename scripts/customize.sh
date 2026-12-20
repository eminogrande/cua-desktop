#!/usr/bin/env bash
# Called inside the unbooted Cua disk. The host provides the mounts, DNS and
# policy-rc.d. Leave all display and login selection to the runtime overlay.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
[[ $EUID == 0 && $(dpkg --print-architecture) == amd64 ]]
[[ $(cat /etc/cua-image/variant) == vm && $(id -u cua) == 1000 ]]
[[ -x /usr/sbin/policy-rc.d && -s /boot/efi/EFI/BOOT/BOOTX64.EFI ]]
grep -q 'root=LABEL=cloudimg-rootfs' /boot/grub/grub.cfg
if ! grep -q grub_platform /boot/grub/grub.cfg; then
    # shellcheck disable=SC2016 # evaluated by GRUB
sed -i '/^serial --unit/i if [ "$grub_platform" = pc ]; then' /boot/grub/grub.cfg
sed -i '/^terminal_output console serial/a fi' /boot/grub/grub.cfg
fi
grep -q '^VERSION_CODENAME=noble$' /etc/os-release

# Scope this install to the Ubuntu archive and Tailscale. The preinstalled
# browsers and developer tools retain Cua's repositories and versions.
key=/usr/share/keyrings/tailscale-archive-keyring.gpg
curl -fsSL --retry 5 --retry-all-errors https://pkgs.tailscale.com/stable/ubuntu/noble.noarmor.gpg -o "$key"
chmod 0644 "$key"
echo "deb [signed-by=$key] https://pkgs.tailscale.com/stable/ubuntu noble main" >/etc/apt/sources.list.d/tailscale.list
sources=$(mktemp -d)
chmod 0755 "$sources"
trap 'rm -rf "$sources"' EXIT
cp /etc/apt/sources.list.d/{ubuntu.sources,tailscale.list} "$sources/"
apt_opts=(-o "Dir::Etc::sourceparts=$sources" -o Acquire::Retries=5 -o APT::Update::Error-Mode=any)
apt-get "${apt_opts[@]}" update

# Build an initramfs that includes both virtio and NVMe support, independent
# of whatever hardware is visible to the build runner.
mkdir -p /etc/initramfs-tools/conf.d
printf 'MODULES=most\nRESUME=none\n' >/etc/initramfs-tools/conf.d/cua-desktop
printf 'lightdm shared/default-x-display-manager select lightdm\n' | debconf-set-selections
apt-get "${apt_opts[@]}" install -y --no-install-recommends \
  linux-generic-hwe-24.04 linux-firmware intel-microcode firmware-sof-signed \
  initramfs-tools cloud-init cloud-guest-utils gdisk e2fsprogs \
  network-manager network-manager-gnome wpasupplicant iw wireless-regdb rfkill \
  bluez blueman upower tlp fwupd \
  pipewire-audio wireplumber libspa-0.2-bluetooth alsa-ucm-conf alsa-utils pavucontrol \
  xorg xserver-xorg-input-libinput xserver-xorg-video-dummy xinput x11-utils \
  libgl1-mesa-dri mesa-vulkan-drivers intel-media-va-driver \
  lightdm lightdm-gtk-greeter xfce4-power-manager xfce4-power-manager-plugins \
  xfce4-screensaver xfce4-pulseaudio-plugin xfce4-notifyd mousepad \
  kbd lsb-release dbus-user-session dbus-x11 libpam-systemd policykit-1-gnome gnome-keyring libpam-gnome-keyring \
  gvfs-backends thunar-volman udisks2 \
  at-spi2-core libatk-adaptor x11-xserver-utils xauth ffmpeg tigervnc-tools x11vnc novnc websockify tailscale openssh-server qemu-guest-agent

# Cua's BIOS and EFI GRUB both load /boot/vmlinuz and /boot/initrd.img.
# Keep them paired when APT installs or removes a kernel, including on a VPS.
# The original generic kernel stays available as a fallback.
install -d /etc/kernel/{postinst.d,postrm.d}
cat >/etc/kernel/postinst.d/zz-cua-boot <<'HOOK'
#!/bin/sh
set -eu
for v in $(find /boot -maxdepth 1 -type f -name 'vmlinuz-*-generic' -printf '%f\n' | sort -Vr); do
    initrd=initrd.img-${v#vmlinuz-}
    [ -s "/boot/$initrd" ] || continue
    ln -sfn "$v" /boot/vmlinuz
    ln -sfn "$initrd" /boot/initrd.img
    exit 0
done
echo 'No bootable generic kernel and initramfs pair found' >&2
exit 1
HOOK
chmod 0755 /etc/kernel/postinst.d/zz-cua-boot
ln -sfn ../postinst.d/zz-cua-boot /etc/kernel/postrm.d/zz-cua-boot
kernel=$(find /boot -maxdepth 1 -type f -name 'vmlinuz-*-generic' -printf '%f\n' | sort -V | tail -n1)
[[ -n $kernel ]]
update-initramfs -u -k "${kernel#vmlinuz-}"
/etc/kernel/postinst.d/zz-cua-boot
[[ $(readlink /boot/vmlinuz) == "$kernel" && -s /boot/initrd.img ]]

# Use the real user's graphical session instead of Cua's KubeVirt services.
# Retain the upstream binaries, fixtures and original service definitions.
systemctl disable cua-desktop.service cua-audio.service cua-spacesd.service \
  cua-env-token-sync.service cua-volume-helper.service tailscaled.service
for unit in pipewire.socket pipewire.service pipewire-pulse.socket pipewire-pulse.service \
            wireplumber.service filter-chain.service; do
    path=/etc/systemd/user/$unit
    if [[ $(readlink "$path" || :) == /dev/null ]]; then rm "$path"; fi
done
install -d /usr/local/share/cua-desktop
mv /etc/pipewire/pipewire.conf.d/10-cua-virtual-devices.conf /usr/local/share/cua-desktop/
rm -f /home/cua/.config/autostart/{nm-applet,blueman,xfce4-power-manager,xfce4-screensaver}.desktop
rm -f /home/cua/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml
groupadd --system --force netdev
groupadd --system --force plugdev
usermod -aG netdev,plugdev cua
printf '/usr/sbin/lightdm\n' >/etc/X11/default-display-manager
ln -sfn /usr/lib/systemd/system/lightdm.service /etc/systemd/system/display-manager.service
systemctl set-default graphical.target

# Use NetworkManager for laptop Wi-Fi and automatic wired DHCP on virtio.
rm -f /etc/netplan/99-kubevirt.yaml /etc/netplan/50-cloud-init.yaml
printf 'network:\n  version: 2\n  renderer: NetworkManager\n' >/etc/netplan/01-cua-desktop.yaml
chmod 0600 /etc/netplan/01-cua-desktop.yaml
systemctl enable NetworkManager.service systemd-resolved.service bluetooth.service tlp.service ssh.socket
systemctl disable systemd-networkd.service systemd-networkd.socket \
  systemd-networkd-wait-online.service NetworkManager-wait-online.service

# Import NoCloud, ConfigDrive or Hetzner keys into the existing cua account. Also run
# growpart/resizefs and create unique SSH host keys on media without a seed.
echo 'policy: enabled' >/etc/cloud/ds-identify.cfg
cat >/etc/cloud/cloud.cfg.d/99-cua-cloud.cfg <<'CLOUD'
datasource_list: [NoCloud, ConfigDrive, Hetzner, None]
network: {config: disabled}
system_info:
  default_user:
    name: cua
users: [default]
disable_root: true
ssh_pwauth: false
ssh_deletekeys: true
growpart: {mode: auto, devices: ["/"]}
resize_rootfs: true
apt: {preserve_sources_list: true}
CLOUD

apt-get clean
rm -rf /var/lib/apt/lists/* /var/lib/cloud/instance /var/lib/cloud/instances
rm -f /etc/ssh/ssh_host_* /var/lib/dbus/machine-id /var/lib/systemd/random-seed
rm -f /etc/cua/env-token /var/lib/tailscale/tailscaled.state
install -o root -g root -m 0444 /dev/null /etc/machine-id
