#!/usr/bin/env bash
# Download a tested build from this repository. Never opens block devices.
set -euo pipefail
cd "$PWD"
case "${1:-}" in
    thinkpad) suffix=raw.zst ;;
    vps) suffix=qcow2 ;;
    *) echo "Usage: bash download.sh thinkpad|vps [release-tag]" >&2; exit 2 ;;
esac
tag=${2:-v0.1.0-alpha.1}
[[ $tag =~ ^[a-zA-Z0-9.-]+$ ]] || exit 2
base="https://github.com/eminogrande/cua-desktop/releases/download/$tag"
file="cua-desktop-24.04-amd64.$suffix"
[[ ! -e $file && ! -L $file ]] || { echo "$file already exists. Choose an empty directory." >&2; exit 1; }
work=$(mktemp -d ./.cua-download-XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
hash=(sha256sum)
if ! command -v sha256sum >/dev/null; then hash=(shasum -a 256); fi
fetch() { curl --proto '=https' --retry 5 --connect-timeout 30 -fLSs "$base/$1" -o "$work/$1"; }
check() {
    local sum
    sum=$("${hash[@]}" "$work/$1" | awk '{print $1}')
    [[ $sum == "$2" ]] || { echo "Checksum failed for $1" >&2; exit 1; }
}
fetch SHA256SUMS
fetch PARTS.sha256
digest=$(awk -v name="$file" '$2==name {print $1}' "$work/SHA256SUMS")
[[ $digest =~ ^[a-f0-9]{64}$ ]]
number=0
while read -r expected part; do
    part=${part#./}
    [[ $part == "$file.part-"* ]] || continue
    [[ $part == "$file.part-$(printf '%03d' "$number")" ]] || exit 1
    echo "Downloading $part"
    fetch "$part"
    check "$part" "$expected"
    cat "$work/$part" >>"$work/$file"
    rm "$work/$part"
    number=$((number+1))
done <"$work/PARTS.sha256"
((number > 0)) || { echo 'No matching release parts' >&2; exit 1; }
check "$file" "$digest"
mv "$work/$file" "$file"
echo "Verified $file"
