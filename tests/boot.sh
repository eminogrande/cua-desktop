#!/usr/bin/env bash
# Boot a disposable test overlay. The supplied disk is always read-only.
set -euo pipefail
firmware=${2:-uefi}
mode=${3:-headless}
if [[ $# -lt 1 || $# -gt 3 || ! $firmware =~ ^(uefi|bios)$ || ! $mode =~ ^(headless|local)$ ]]; then
    echo "Usage: $0 image.qcow2 [uefi|bios] [headless|local]" >&2
    exit 2
fi
image=$(realpath -e "$1")
umask 077
tmp=$(mktemp -d)
vm=
stop_tunnel() {
    if [[ -S tunnel ]]; then
        ssh -F /dev/null -S tunnel -O exit cua@127.0.0.1 2>/dev/null || true
    fi
}
cleanup() {
    rc=$?
    trap - EXIT
    stop_tunnel
    if [[ $vm ]]; then
        if (( rc != 0 )); then
            echo "Boot test failed ($firmware, $mode). Last serial output:" >&2
            tail -n 80 "$tmp/serial.log" >&2 || true
        fi
        kill "$vm" 2>/dev/null || true
        wait "$vm" 2>/dev/null || true
    fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
cd "$tmp"
qemu-img create -q -f qcow2 -F qcow2 -b "$image" disposable.qcow2
qemu-img resize -q disposable.qcow2 +4G
ssh-keygen -q -t ed25519 -N '' -C cua-boot-test -f key
printf 'instance-id: cua-boot-test\nlocal-hostname: cua-test\n' >meta-data
printf '#cloud-config\nssh_authorized_keys:\n  - %s\n' "$(cat key.pub)" >user-data
genisoimage -quiet -output seed.iso -volid cidata -joliet -rock user-data meta-data

args=()
if [[ $firmware == uefi ]]; then
    ovmf=${OVMF_DIR:-/usr/share/OVMF}
    suffix=_4M
    [[ -e $ovmf/OVMF_CODE_4M.fd ]] || suffix=''
    cp "$ovmf/OVMF_VARS$suffix.fd" vars.fd
    chmod 600 vars.fd
    args+=(-drive "if=pflash,format=raw,readonly=on,file=$ovmf/OVMF_CODE$suffix.fd"
           -drive "if=pflash,format=raw,file=vars.fd")
fi
if [[ $mode == local ]]; then
    args+=(-device virtio-vga -smbios "type=1,product=CuaDesktopLocalTest")
fi
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
    args+=(-accel kvm -cpu host)
else
    args+=(-accel tcg -cpu max)
fi
# Reserve distinct ephemeral port numbers for QEMU and each local forward.
read -r port viewer novnc vnc < <(python3 -c '
import socket
sockets = [socket.socket() for _ in range(4)]
for s in sockets:
    s.bind(("127.0.0.1",0))
print(*(s.getsockname()[1] for s in sockets))')
remote=(ssh -F /dev/null -i key -p "$port" -o BatchMode=yes -o IdentitiesOnly=yes
        -o ConnectTimeout=6 -o UserKnownHostsFile=known_hosts -o StrictHostKeyChecking=accept-new)
host=cua@127.0.0.1
boot() {
    echo "Booting $image ($firmware, $mode, boot $1)"
    qemu-system-x86_64 -machine q35 -m 3584 -smp 2 -vga none -display none -monitor none \
        -serial file:serial.log -no-reboot "${args[@]}" \
        -drive file=disposable.qcow2,if=virtio,format=qcow2 \
        -drive file=seed.iso,if=virtio,format=raw,readonly=on \
        -nic "user,model=virtio-net-pci,restrict=on,hostfwd=tcp:127.0.0.1:$port-:22" &
    vm=$!
    local deadline=$((SECONDS + ${BOOT_TIMEOUT:-900}))
    until "${remote[@]}" "$host" true </dev/null 2>ssh.log; do
        if ! kill -0 "$vm" || (( SECONDS >= deadline )); then
            cat ssh.log >&2
            exit 1
        fi
        sleep 4
    done
}

check_guest() {
    timeout 15m "${remote[@]}" "$host" sudo -n bash -s -- "$firmware" "$mode" <<'GUEST'
set -Eeuo pipefail
trap 'echo "Guest check failed at line $LINENO ($BASH_COMMAND)" >&2; systemctl --failed --no-pager; ss -ltn; journalctl -b -p warning -n 35 --no-pager' ERR
wait_for() {
    local end=$((SECONDS + 180))
    until "$@" >/dev/null 2>&1; do
        if (( SECONDS > end )); then "$@"; return; fi
        sleep 3
    done
}
ports() { ss -H -ltn "sport = :$1" | awk '{print $4}'; }
actual=bios
if [[ -d /sys/firmware/efi ]]; then actual=uefi; fi
wait_for test -s /run/cua-desktop-mode
[[ $1 == "$actual" && $(cat /run/cua-desktop-mode) == "$2" ]]
[[ $(uname -r) == *-generic && $(readlink -f /boot/vmlinuz) == "/boot/vmlinuz-$(uname -r)" ]]
dpkg-query -W linux-generic-hwe-24.04
wait_for systemctl is-active --quiet lightdm
wait_for pgrep -u cua -x xfce4-session
wait_for desktop-env xdpyinfo
if [[ $2 == local ]]; then
    # A connected native output on virtio-vga, without the dummy configuration.
    [[ ! -s /run/cua-xorg.conf ]]
    desktop-env xrandr --current | awk '
        $1 !~ /^(DUMMY[0-9]+|screen)$/ && / connected (primary )?[0-9]+x[0-9]+/ {print; found=1}
        END {exit !found}'
else
    desktop-env xrandr --current | grep -E '^DUMMY[0-9]+ connected (primary )?1920x1080'
fi
# Only on the disposable VM, prove a second master pointer can be created.
desktop-env xinput create-master cua-check
pointer=$(desktop-env xinput list --id-only 'cua-check pointer')
[[ $pointer =~ ^[0-9]+$ ]]
desktop-env xinput remove-master "$pointer"
wait_for systemctl is-active --quiet tailscaled
wait_for curl -fsS --max-time 5 http://127.0.0.1:3211/health
wait_for curl -fsS --max-time 5 http://127.0.0.1:6080/vnc.html
wait_for python3 -c 'import socket; s=socket.create_connection(("127.0.0.1",5900),5); assert s.recv(12).startswith(b"RFB ")'
for p in 3211 6080 5900; do
    listeners=$(ports "$p")
    grep -Fx "127.0.0.1:$p" <<<"$listeners"
    if grep -Ev "^(127[.]0[.]0[.]1|\[::1\]):$p$" <<<"$listeners"; then exit 1; fi
done
# Includes AT-SPI, X11 capture, Cua Driver and Chromium CDP.
timeout 300 desktop-env /usr/local/bin/desktop test </dev/null
timeout 240 cloud-init status --wait
runuser -u cua -- /usr/local/bin/desktop diff
# Both partition and filesystem must have grown into the extra 4 GiB.
[[ $(findmnt -n -o SOURCE /) == /dev/vda3 ]]
disk=$(( $(cat /sys/class/block/vda/size) * 512 ))
part=$(( $(cat /sys/class/block/vda3/size) * 512 ))
fs=$(( $(stat -f -c %b /) * $(stat -f -c %S /) ))
(( part > disk - 80*1024*1024 && fs > part*95/100 ))
echo "Booted $actual $2 on $(uname -r), root filesystem $fs bytes"

GUEST
}

check_pair() {
    # Use the installed helper with Cua's offline, loopback-only transport.
    # No account, external relay, test credentials or public listeners.
    timeout 240 "${remote[@]}" "$host" bash -s -- "$1" <<'GUEST'
set -euo pipefail
export CUA_TELEMETRY=0
if [[ $1 == 1 ]]; then
    helper=/usr/local/lib/cua-desktop/pair
    grep -Fq -- '--share desktop --remote' "$helper"
    sed 's/--share desktop --remote/--share desktop --direct 127.0.0.1:3267/' "$helper" |
        bash -s -- cua-test >/dev/null
fi
[[ $(loginctl show-user cua -p Linger --value) == yes ]]
systemctl --user is-enabled --quiet cua-spacesd-host.service
curl --retry 25 --retry-delay 2 --retry-connrefused --max-time 5 -fsS http://127.0.0.1:3267/health >/dev/null
systemctl --user is-active --quiet cua-spacesd-host.service
pid=$(systemctl --user show -p MainPID --value cua-spacesd-host.service)
screen=$(desktop-env printenv DISPLAY)
grep -zFxq "DISPLAY=$screen" "/proc/$pid/environ"
echo "Cua host reached on XFCE display $screen on boot $1"
GUEST
}

check_tunnel() {
    # Authenticate from the host and open exactly the paths used remotely.
    "${remote[@]}" -MNf -S tunnel -o ExitOnForwardFailure=yes \
        -L "127.0.0.1:$viewer:127.0.0.1:3211" \
        -L "127.0.0.1:$novnc:127.0.0.1:6080" \
        -L "127.0.0.1:$vnc:127.0.0.1:5900" "$host"
    curl --noproxy '*' -fsS --max-time 15 "http://127.0.0.1:$viewer/health" >/dev/null
    curl --noproxy '*' -fsS --max-time 15 "http://127.0.0.1:$novnc/vnc.html" >/dev/null
    python3 - "$vnc" <<'PYTHON'
import socket, sys
with socket.create_connection(("127.0.0.1", int(sys.argv[1])), timeout=15) as conn:
    if not conn.makefile("rb").read(12).startswith(b"RFB "):
        raise SystemExit("Expected a VNC server through the SSH tunnel")
PYTHON
    stop_tunnel
    echo "Reached Cua viewer, noVNC and VNC through SSH"
}

boots=1
if [[ $firmware == uefi && $mode == local ]]; then boots=2; fi
for ((i=1; i<=boots; i++)); do
    # Reuse the same disk, UEFI variables, seed and SSH host identity.
    boot "$i"
    check_guest
    if [[ $firmware == uefi ]]; then check_pair "$i"; fi
    check_tunnel
    "${remote[@]}" "$host" sudo -n systemd-run --quiet --on-active=3s /usr/bin/systemctl poweroff
    timeout 150 tail --pid="$vm" -f /dev/null
    wait "$vm"
    vm=
    echo "Passed $firmware $mode boot $i"
done
