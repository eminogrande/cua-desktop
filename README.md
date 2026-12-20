# Cua Desktop

[![Build Cua Desktop](https://github.com/eminogrande/cua-desktop/actions/workflows/build.yml/badge.svg)](https://github.com/eminogrande/cua-desktop/actions/workflows/build.yml)

Use your daily XFCE desktop to watch an agent work, reproduce a failure and test the same fix on a KVM server.

**One Ubuntu 24.04 amd64 disk, two exports.** The build downloads [Cua’s published Linux VM](https://cua.ai/docs/cua-sdk/reference/os-image-catalog) by digest, customizes it once, then compares the qcow2 and decompressed raw disk byte for byte. Both use the `cua` account, the same generic HWE kernel, Chromium, Firefox, Cua Driver, X11, AT-SPI and PipeWire. This is an independent project.

**Experimental.** Test on a spare external SSD before considering the ThinkPad’s internal drive. The supplied disk is unencrypted. The upstream EFI bootloader is unsigned. See [hardware checks](#try-the-thinkpad) before relying on it for daily use.

| On boot | ThinkPad X1 Carbon Gen 7 | KVM VPS |
|---|---|---|
| Display | Native Xorg, internal panel or external monitor | Xorg dummy at 1920×1080 |
| Sign-in | Set the first password on tty1, then sign in with LightDM | Automatic XFCE session, SSH key via cloud-init |
| Audio | Laptop speakers, microphone and Bluetooth | Upstream virtual devices |
| Remote handoff | Off | Cua viewer and noVNC on loopback, Tailscale available |
| Power | Laptop power management | Virtual screen stays on |

## Get the disk

**[Download v0.1.0-alpha.1](https://github.com/eminogrande/cua-desktop/releases/tag/v0.1.0-alpha.1)** · [Boot test log](https://github.com/eminogrande/cua-desktop/actions/runs/50588575208) · [Build from source](#build-on-debian-or-ubuntu)

Download [download.sh](https://github.com/eminogrande/cua-desktop/releases/download/v0.1.0-alpha.1/download.sh) to an empty directory. Review [the script](download.sh), then choose one command. It downloads the numbered parts for that target, checks each SHA-256, joins them and verifies the final file. It never flashes a drive.

```bash
bash download.sh thinkpad
# or
bash download.sh vps
```

The first release passed three QEMU boots on kernel `7.0.0-44-generic`. Headless tests found a 1920×1080 display, captured the desktop, enumerated apps, created a second master pointer and discovered a local page through Chromium CDP. The local boot used a simulated display and a disposable test password. It checked the enrollment service and LightDM greeter. Test the real keyboard, screen, Wi-Fi, battery, audio and suspend on the laptop before migrating.

### Download a recent CI build

1. Open [Build Cua Desktop](https://github.com/eminogrande/cua-desktop/actions/workflows/build.yml). Choose a successful image run and download **cua-desktop-amd64** from **Artifacts**. GitHub requires sign-in. The artifact expires after three days.
2. Extract the ZIP in a new directory and run `sha256sum -c SHA256SUMS`.
3. Use `cua-desktop-24.04-amd64.qcow2` for KVM or `cua-desktop-24.04-amd64.raw.zst` for physical media.

### Publish or assemble a release

Maintainers can choose **Run workflow → main → Publish a public prerelease**. [Release downloads](https://github.com/eminogrande/cua-desktop/releases) use numbered files to fit GitHub’s per-file limit. In an empty directory with all the parts and checksum files, run

```bash
sha256sum -c PARTS.sha256
for suffix in qcow2 raw.zst; do
  name="cua-desktop-24.04-amd64.$suffix"
  cat "$name".part-* > "$name"
done
sha256sum -c SHA256SUMS
```

## Build on Debian or Ubuntu

Use a disposable x86-64 Linux builder with sudo, loop devices, 25 GiB of free space and at least 6 GiB of RAM. KVM speeds up testing. Do not run the build under sudo. It requests sudo only for host package installation and the offline customization pass. Review the upstream trust and licensing notes below.

```bash
sudo apt-get update && sudo apt-get install -y make git
git clone https://github.com/eminogrande/cua-desktop.git
cd cua-desktop
make deps
make all
```

`make build` creates both exports in `dist/`. `make test` boots throwaway overlays on the same qcow2. CI gates downloads on three boots. Tests cover UEFI and BIOS, a simulated local login, cloud-init key import and root growth, XFCE, MPX master pointer creation, AT-SPI, capture, the Cua app list, Chromium CDP and the remote listeners.

## Try the ThinkPad

1. Back up the laptop and keep the internal drive untouched. From a Linux workstation, run `zstd -d cua-desktop-24.04-amd64.raw.zst`.
2. Use **GNOME Disks → select the spare external SSD → menu → Restore Disk Image**. Check the model, capacity and serial number. This erases the entire selected drive. Use at least 32 GB with 512-byte logical sectors.
3. Boot the ThinkPad with **F12** and select the external SSD in UEFI mode. The stock loader requires a firmware configuration that permits unsigned boot. Keep disk recovery keys available before changing firmware settings. Disconnect any second copy of this image to avoid duplicate filesystem labels.
4. Set the `cua` password at the first prompt, then sign in to XFCE. Open a terminal and run `desktop test`. Try Wi-Fi, both speakers and microphone, webcam, TrackPoint, Bluetooth, brightness keys and lid suspend/resume. Verify the screen locks on resume.
5. Check `lsblk -f` and `df -h /` for the expanded root. Keep using the external SSD until you are confident about the hardware and have an independent recovery plan.

## Boot on KVM

Use virtio disk and network, DHCP and at least 4 GiB of RAM. Attach your public key before first boot. Your provider must support NoCloud or ConfigDrive. For local QEMU, make a separate NoCloud ISO from a public key and use a copy of the image.

```bash
bash scripts/seed.sh ~/.ssh/id_ed25519.pub seed.iso
qemu-img create -f qcow2 -F qcow2 -b "$PWD/dist/cua-desktop-24.04-amd64.qcow2" my-vps.qcow2 40G
qemu-system-x86_64 -enable-kvm -cpu host -smp 2 -m 4096 -display none -vga none \
  -drive file=my-vps.qcow2,format=qcow2,if=virtio \
  -drive file=seed.iso,format=raw,readonly=on,if=virtio \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 -serial mon:stdio
```

For that example, connect with `ssh -p 2222 cua@127.0.0.1`. For a VPS, substitute its address for `HOST`. Start with `ssh cua@HOST`, then run `sudo tailscale up` and sign into your tailnet if you want a private network path. The image includes the local `cua` account and no preset password, personal SSH keys or Tailscale enrollment.

To watch or take over, run the tunnel from your own computer. Use the tailnet hostname for `HOST` after enrollment.

```bash
ssh -N -L 3211:127.0.0.1:3211 -L 6080:127.0.0.1:6080 cua@HOST
```

- Open [Cua viewer](http://127.0.0.1:3211/viewer/). For a Cua client use the environment token from `ssh cua@HOST cat /run/cua/env-token`. This token grants control of the session. Keep it private.
- For browser takeover open [noVNC](http://127.0.0.1:6080/vnc.html). Retrieve the session password with `ssh cua@HOST cat /run/user/1000/vnc-password`.
- Run Cua Driver through SSH with `ssh -T cua@HOST desktop-env /home/cua/.local/bin/cua-driver mcp`. For a quick read-only check use `ssh cua@HOST desktop-env /home/cua/.local/bin/cua-driver call list_apps '{}'`.

The headless account retains upstream passwordless sudo. Restrict SSH to trusted keys and protect the provider console. The hardware first-login service retires that sudo rule once the password is set. Only use trusted agents on your daily session. An agent can interact with the same windows and data you can.

## Compare machines and update

| Command | What it checks or changes |
|---|---|
| `desktop doctor` | Active display, kernel, Driver service and upstream diagnostics |
| `desktop test` | Live capture, accessibility, app discovery and an isolated local Chromium test page |
| `desktop diff` | Managed file hashes, installed package versions and Driver version vs this build |
| `desktop diff --upstream` | Package changes from the original Cua VM |
| `desktop chrome` | Optional Google Chrome download from Google on this machine |
| `make upstream` | Compare the locked base with Cua’s current amd64 digest |

From your ThinkPad, use `ssh cua@HOST desktop fingerprint > vps.txt` and `desktop diff vps.txt` to compare the two installs. The comparison excludes personal data, browser profiles, private keys and live XFCE preferences. Use the same release on both machines. Installing software separately, including Chrome, changes the package comparison.

To update a deployed overlay, review a trusted checkout, run `desktop update .` from that directory on both machines and reboot. `desktop rollback` restores the prior managed files and Driver symlink from the most recent update. It does not undo APT operations, new files, personal settings or a base-image replacement. Use OS backups for full recovery.

To review an upstream bump, run `python3 scripts/refresh.py > build.lock` or pass a stable Driver version as its first argument. Review `diff -u upstream.lock build.lock` before replacing the lock. Rebuild and rerun all boots. APT resolves current Ubuntu and Tailscale packages at build time, so independent builds can differ. The release includes the exact package list.

## How it works

- [Upstream VM layout](https://github.com/trycua/cua/blob/618b5ee7e4fbf28a22a90fc645048a247b545dc8/libs/images/common/disk-builder/make-disk.sh) uses GPT with BIOS boot, EFI and ext4 root. The builder keeps that layout, the Cua desktop user and the upstream Chromium and Firefox packages.
- [Display selection](overlay/usr/local/lib/cua-desktop/mode) happens before LightDM. KVM virtual connectors can look connected, so the default uses virtualization detection. Set `/etc/cua-desktop/mode` to `local`, `headless` or `auto` and reboot to override. Generated display and audio files live in `/run`.
- Upstream uses Xvfb. This derivative uses real Xorg on both targets. MPX support does not guarantee background control in every toolkit. Compare behavior against [Cua’s platform notes](https://cua.ai/docs/cua-driver).
- [Boot tests](tests/boot.sh) use disposable disks and keys. A successful local-mode simulation does not verify the real Intel GPU, power management or audio.

## Upstream notices

This community project is unaffiliated with Cua, Canonical and Lenovo. The repository contains build instructions and original integration files. Upstream components keep their respective licenses and notices, including [Cua Driver](https://github.com/trycua/cua/tree/main/libs/cua-driver), [Cua Spaces](https://github.com/trycua/cua/blob/main/libs/cua-spacesd/LICENSE) and packages recorded under `/usr/share/doc` in the disk. Review upstream redistribution conditions before publishing modified disks. Google Chrome is installed separately on request.
