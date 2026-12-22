# Cua Desktop

[![Build Cua Desktop](https://github.com/eminogrande/cua-desktop/actions/workflows/build.yml/badge.svg)](https://github.com/eminogrande/cua-desktop/actions/workflows/build.yml)

Leave a ThinkPad at home, open it from Cua Spaces and watch the same session on its physical screen. Use the same commands for a KVM server.

**One Ubuntu 24.04 amd64 disk, two exports.** The build downloads [Cua’s published Linux VM](https://cua.ai/docs/cua-sdk/reference/os-image-catalog) by digest, customizes it once, then compares the qcow2 and decompressed raw disk byte for byte. Both use the `cua` account, the same generic HWE kernel, Chromium, Firefox, Cua Driver, X11, AT-SPI and PipeWire. This is an independent project.

**Experimental.** Test on a spare external SSD before considering the ThinkPad’s internal drive. The supplied disk is unencrypted. The upstream EFI bootloader is unsigned. See [hardware checks](#try-the-thinkpad) before relying on it for daily use.

**Unattended by default.** Both targets log in as `cua` and start Cua Driver, the Cua viewer, VNC, noVNC, SSH and Tailscale. Pair with Cua once per machine. Enroll in Tailscale separately if you want the SSH fallback. The public image has no preset password, personal keys or account tokens. Anyone with access to the keyboard or VM console can use the open session, including passwordless sudo on a fresh install. Automatic idle and resume locking are disabled.

| Hardware | ThinkPad X1 Carbon Gen 7 | KVM VPS |
|---|---|---|
| Display | Native Xorg on the panel or external monitor | Xorg dummy at 1920×1080 |
| Audio | Speakers, microphone and Bluetooth | Virtual devices |
| Power | Stays awake on AC, requests suspend on battery lid close when undocked | Always on |

## Connect with Cua Spaces

1. Boot the machine and connect it to the internet. On the ThinkPad, save Wi-Fi as an automatically connecting system connection or use wired Ethernet.
2. In an XFCE terminal as `cua`, or over SSH to the VPS as `cua`, run the following. Use a unique name such as `cua-hetzner` on the server.

```bash
desktop pair cua-thinkpad
```

3. If prompted, approve the code in your browser. On your other computer, open **Cua Spaces → Computers → cua-thinkpad → Desktop**. This shares the active screen, input, shell and files with your Cua account. There is no second desktop.
4. Before leaving, reboot and reconnect from another network. On the ThinkPad, test again on AC with the lid closed. Keep it plugged in and ventilated. Leave the lid open if the panel disappears on your hardware.

[The pairing helper](overlay/usr/local/lib/cua-desktop/pair) runs the installed [Cua host setup](https://cua.ai/docs/spaces/guides/add-a-computer) as a user service. The service loads the current XFCE display at startup. The helper enables systemd lingering for `cua` to keep it running after you disconnect SSH. To check the native connection, run `cua host status`. To stop sharing through your Cua account, use `cua host stop`. The independent SSH path below stays available.

### Already running alpha.1

Run these commands on each alpha.1 installation. If you have no checkout on that machine, first run `git clone https://github.com/eminogrande/cua-desktop.git`. This update keeps your data. Save your work before rebooting.

```bash
cd cua-desktop
git pull --ff-only
desktop update .
sudo reboot
```

After reboot, run `desktop pair cua-thinkpad` once as `cua`. The overlay update keeps your existing password and sudo policy. It does not replace cloud-init or modify your provider data. Fresh alpha.2 disks also include Hetzner metadata detection.

## Get the disk

**[Download v0.1.0-alpha.2](https://github.com/eminogrande/cua-desktop/releases/tag/v0.1.0-alpha.2)** · [Boot test log](https://github.com/eminogrande/cua-desktop/actions/runs/50592378544) · [Build from source](#build-on-debian-or-ubuntu)

Download [download.sh](https://github.com/eminogrande/cua-desktop/releases/download/v0.1.0-alpha.2/download.sh) to an empty directory. Review [the script](download.sh), then choose one command. It downloads the numbered parts for that target, checks each SHA-256, joins them and verifies the final file. It never flashes a drive.

```bash
bash download.sh thinkpad
# or
bash download.sh vps
```

The test suite boots a headless VM under UEFI and BIOS, then boots the same simulated laptop twice. Every boot checks XFCE autologin, AT-SPI, X11 capture, a second master pointer, app discovery, Chromium CDP and SSH forwarding to Cua, noVNC and VNC. The UEFI boots also use Cua’s direct loopback transport to check the host service on the active XFCE display, including after restart. The VM tests use temporary SSH keys. They cannot sign into your Cua account or Tailscale network, or verify a physical lid switch or a live Hetzner server.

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

`make build` creates both exports in `dist/`. `make test` boots throwaway overlays on the same qcow2. CI makes the disks available after all four boots pass. Each also checks cloud-init SSH key import and automatic growth of the root filesystem.

## Try the ThinkPad

1. Back up the laptop and keep the internal drive untouched. From a Linux workstation, run `zstd -d cua-desktop-24.04-amd64.raw.zst`.
2. Use **GNOME Disks → select the spare external SSD → menu → Restore Disk Image**. Check the model, capacity and serial number. This erases the entire selected drive. Use at least 32 GB with 512-byte logical sectors.
3. Boot the ThinkPad with **F12** and select the external SSD in UEFI mode. The stock loader requires a firmware configuration that permits unsigned boot. Keep disk recovery keys available before changing firmware settings. Disconnect any second copy of this image to avoid duplicate filesystem labels.
4. Wait for the automatic XFCE login, then open a terminal and run `desktop test`. Try Wi-Fi, the speakers and microphone, webcam, TrackPoint, Bluetooth and brightness keys. Pair the machine and check that it reconnects after a reboot.
5. Check `lsblk -f` and `df -h /` for the expanded root. Keep using the external SSD until you are confident about the hardware and have an independent recovery plan.

## Boot on KVM

Use virtio disk and network, DHCP and at least 4 GiB of RAM. Attach your public key before first boot. The image accepts NoCloud, ConfigDrive and Hetzner metadata. For a Hetzner Cloud trial, choose an x86 instance with public IPv4, provide your SSH public key when provisioning and check `cloud-init status --long` from the console. Networking uses NetworkManager with DHCP. Provider-specific private networks and IPv6-only configurations are untested. For local QEMU, make a separate NoCloud ISO from a public key and use a copy of the image.

```bash
bash scripts/seed.sh ~/.ssh/id_ed25519.pub seed.iso
qemu-img create -f qcow2 -F qcow2 -b "$PWD/dist/cua-desktop-24.04-amd64.qcow2" my-vps.qcow2 40G
qemu-system-x86_64 -enable-kvm -cpu host -smp 2 -m 4096 -display none -vga none \
  -drive file=my-vps.qcow2,format=qcow2,if=virtio \
  -drive file=seed.iso,format=raw,readonly=on,if=virtio \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 -serial mon:stdio
```

For that example connect with `ssh -p 2222 cua@127.0.0.1`. On the VPS use `ssh cua@HOST` with its actual address and run the same pairing command as on the ThinkPad.

## Connect over Tailscale or SSH

Cua Spaces works independently of this option. The local viewer and noVNC bind to loopback on both machines. They do not require opening web ports on your firewall.

1. On either machine, run `desktop online cua-thinkpad` or `desktop online cua-hetzner` and follow the Tailscale sign-in link. This enables [Tailscale SSH](https://tailscale.com/docs/features/tailscale-ssh). Your tailnet must permit SSH as `cua` and local port forwarding. If you use SSH keys over an existing connection, skip enrollment.
2. On another computer in your tailnet, download [connect.sh](https://github.com/eminogrande/cua-desktop/releases/download/v0.1.0-alpha.2/connect.sh) and run `bash connect.sh cua-thinkpad` or `bash connect.sh cua-hetzner`. Use an SSH-config alias for a nonstandard port. Keep the tunnel open.
3. In another terminal get the current password with `ssh cua@cua-thinkpad cat /run/user/1000/vnc-password`. Open [noVNC](http://127.0.0.1:6080/vnc.html?autoconnect=true). The session password changes at login.

The same tunnel carries the Cua API at `http://127.0.0.1:3211`. For your own Cua client follow [Cua’s direct connection guide](https://cua.ai/docs/cua-sdk/guides/spacesd). Retrieve the per-boot token privately with `ssh cua@HOST cat /run/cua/env-token`. It grants full control. Keep it out of URLs and logs.

To run Cua Driver over SSH, replace HOST with the machine name and use `ssh -T cua@HOST desktop-env /home/cua/.local/bin/cua-driver mcp`. A quick check is `ssh cua@HOST desktop-env /home/cua/.local/bin/cua-driver call list_apps '{}'`.

## Compare machines and update

| Command | What it checks or changes |
|---|---|
| `desktop pair NAME` | Share the active desktop in Cua Spaces |
| `desktop online NAME` | Enroll this machine in Tailscale with SSH enabled |
| `desktop doctor` | Active display, kernel, Driver service and upstream diagnostics |
| `desktop test` | Live capture, accessibility, app discovery and an isolated local Chromium test page |
| `desktop diff` | Managed file hashes, installed package versions and Driver version vs this build |
| `desktop diff --upstream` | Package changes from the original Cua VM |
| `desktop chrome` | Optional Google Chrome download from Google on this machine |
| `make upstream` | Compare the locked base with Cua’s current amd64 digest |

From your ThinkPad, use `ssh cua@HOST desktop fingerprint > vps.txt` and `desktop diff vps.txt` to compare the two installs. The comparison excludes personal data, browser profiles, private keys and live XFCE preferences. Use the same release on both machines. Installing software separately, including Chrome, changes the package comparison.

To update a deployed overlay, review a trusted checkout, run `desktop update .` from that directory on both machines and reboot. `desktop rollback` restores the prior managed files and Driver symlink from the most recent update. It does not undo APT operations, new files, personal settings or a base-image replacement. Use OS backups for full recovery.

### Follow upstream Cua

`upstream.lock` pins the exact Cua base disk (manifest, layer, source revision) and the Cua Driver version this image is built from. Cua publishes new disks and Driver releases on its own schedule, so check from time to time and move the lock forward deliberately. Do not edit the lock by hand.

1. In a checkout, run `make upstream`. It prints `Locked` and `Current` digests. If they match, nothing to do. If not, file or reopen a GitHub issue for the bump so the work is tracked.
2. Run `python3 scripts/refresh.py > build.lock`, or pass the Driver version you want as the first argument, for example `0.79.3`. The script refuses a disk Cua has not marked as passing. Compare the two revisions upstream to see what changed; a disk rebuild with no recipe change is low risk, a Driver release that removes tools is not. Review `diff -u upstream.lock build.lock` and only then replace `upstream.lock`. Keep the fallback version in `scripts/install-driver.sh` in step with the lock.
3. Commit on a branch with a DCO sign-off, push it, and run **Build Cua Desktop → Run workflow → that branch** with **Publish** off. The `image` job builds the disk on the GitHub runner and boots it four times (UEFI and BIOS, headless and simulated laptop). Nothing is downloaded or flashed locally. This takes one to two hours.
4. When the run is green, open a pull request, review the diff and merge. Merging to `main` runs the same build and boot tests again on `main`. If a boot fails, fix on the branch and rerun before merging; do not merge a red run.
5. Decide separately whether to publish a new release. A merge alone changes the code and the next build, never the published downloads.

### Update a running machine or VM

An installed machine never needs the new image to follow this repository. From a trusted checkout on the machine, run `desktop update .` and reboot. This installs the Cua Driver version named in `upstream.lock` after checking its checksum, copies the managed overlay files (scripts, systemd units) and keeps a copy of the previous state; `desktop rollback` restores it. User data, the password and the sudo policy are untouched. Both the ThinkPad and a KVM VM take the same command.

Two things do not arrive that way. APT packages are managed separately, so run `sudo apt-get update && sudo apt-get upgrade` for Ubuntu updates, and install by hand any package a newer release adds to `scripts/customize.sh`. Whatever Cua baked into the base disk itself, such as its kernel, Xorg and browser builds, is replaced only by flashing the new image. Back up first, because a flash erases the disk.
APT resolves current Ubuntu and Tailscale packages at build time, so independent builds of the same lock can differ. The release includes the exact package list.

## How it works

- [Upstream VM layout](https://github.com/trycua/cua/blob/618b5ee7e4fbf28a22a90fc645048a247b545dc8/libs/images/common/disk-builder/make-disk.sh) uses GPT with BIOS boot, EFI and ext4 root. The builder keeps that layout, the Cua desktop user and the upstream Chromium and Firefox packages.
- [Display selection](overlay/usr/local/lib/cua-desktop/mode) happens before LightDM. KVM virtual connectors can look connected, so the default uses virtualization detection. Set `/etc/cua-desktop/mode` to `local`, `headless` or `auto` and reboot to override. Generated display and audio files live in `/run`.
- Upstream uses Xvfb. This derivative uses real Xorg on both targets. MPX support does not guarantee background control in every toolkit. Compare behavior against [Cua’s platform notes](https://cua.ai/docs/cua-driver).
- [Boot tests](tests/boot.sh) use disposable disks and keys. A successful local-mode simulation does not verify the real Intel GPU, power management or audio.

## Upstream notices

This community project is unaffiliated with Cua, Canonical and Lenovo. The repository contains build instructions and original integration files. Upstream components keep their respective licenses and notices, including [Cua Driver](https://github.com/trycua/cua/tree/main/libs/cua-driver), [Cua Spaces](https://github.com/trycua/cua/blob/main/libs/cua-spacesd/LICENSE) and packages recorded under `/usr/share/doc` in the disk. Review upstream redistribution conditions before publishing modified disks. Google Chrome is installed separately on request.
