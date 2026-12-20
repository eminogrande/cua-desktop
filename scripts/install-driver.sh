#!/usr/bin/env bash
# Install the upstream X11 CLI without launching a desktop, agent or daemon.
# Usage inside the Ubuntu guest, as root or cua: bash install-driver.sh [version]
set -euo pipefail
version=${1:-${CUA_DRIVER_VERSION:-0.79.0}}
if (( $# > 1 )) || [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo 'Expected a stable Cua Driver version, e.g. 0.79.0' >&2
    exit 2
fi

# Drop privileges before unpacking into the user's home. Pass the script on
# stdin so that the staging directory itself need not be world-readable.
if (( EUID == 0 )); then
    exec runuser -u cua -- bash -s -- "$version" < "${BASH_SOURCE[0]}"
fi
[[ $(id -un) == cua && $(uname -m) == x86_64 ]] || {
    echo 'Cua Desktop requires the cua account on amd64.' >&2
    exit 1
}

base="https://github.com/trycua/cua/releases/download/cua-driver-rs-v$version"
name="cua-driver-rs-$version-linux-x86_64"
packages="$HOME/.cua-driver/packages"
release="releases/$version-x86_64-unknown-linux-gnu"
mkdir -p "$packages/releases" "$HOME/.local/bin"
work=$(mktemp -d "$packages/.install.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"

# The full release includes both the MIT notice and third-party notices.
for file in SHA256SUMS "$name.tar.gz"; do
    curl -fsSL --proto '=https' --retry 4 --connect-timeout 20 -o "$file" "$base/$file"
done
digest=$(awk -v file="$name.tar.gz" '$2 == file || $2 == "*" file { print $1 }' SHA256SUMS)
[[ $digest =~ ^[[:xdigit:]]{64}$ ]] || {
    echo "Missing or ambiguous checksum for $name.tar.gz" >&2
    exit 1
}
if [[ -n ${CUA_DRIVER_SHA256:-} && $digest != "$CUA_DRIVER_SHA256" ]]; then
    echo "Cua Driver checksum does not match upstream.lock" >&2
    exit 1
fi
printf '%s  %s\n' "$digest" "$name.tar.gz" | sha256sum --check -
tar -xzf "$name.tar.gz" --no-same-owner \
    "$name/cua-driver" "$name/cua-cursor-theme" "$name/LICENSE" "$name/THIRD_PARTY_NOTICES.md"
chmod 0755 "$name/cua-driver" "$name/cua-cursor-theme"
"$name/cua-driver" --version

# Keep the official layout for future updates. Switch only after verification.
mkdir -p "$packages/$release"
for file in cua-driver cua-cursor-theme LICENSE THIRD_PARTY_NOTICES.md; do
    mv -Tf "$name/$file" "$packages/$release/$file"
done
printf '%s\n' "$digest" > "$packages/$release/archive.sha256"
ln -s "$release" current
mv -Tf current "$packages/current"
ln -sfn "$packages/current/cua-driver" "$HOME/.local/bin/cua-driver"
