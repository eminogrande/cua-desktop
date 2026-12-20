#!/bin/bash
# Apply the versioned desktop overlay. APT packages are managed separately.
set -euo pipefail
cd "${1:?source directory}"
[[ $EUID == 0 && -d overlay && -f upstream.lock ]]
share=/usr/local/share/cua-desktop
install -d "$share"
if [[ -f $share/files ]]; then
    tar -C / -cpf "$share/previous.tar.tmp" -T "$share/files" \
        usr/local/share/cua-desktop/{upstream.lock,files,config.sha256}
    mv "$share/previous.tar.tmp" "$share/previous.tar"
    readlink /home/cua/.cua-driver/packages/current >"$share/previous-driver"
fi
# shellcheck source=upstream.lock
source ./upstream.lock
CUA_DRIVER_SHA256="$DRIVER_SHA256" bash scripts/install-driver.sh "$DRIVER"
# Remove only retired files that this project installed in alpha.1.
if [[ -f $share/files ]]; then
    for path in etc/systemd/system/cua-first-login.service \
                etc/systemd/system/tailscaled.service.d/mode.conf usr/local/lib/cua-desktop/enroll; do
        if grep -Fxq "$path" "$share/files"; then rm -f "/$path"; fi
    done
fi
cp -a --no-preserve=ownership overlay/. /
install -m 644 upstream.lock "$share/upstream.lock"
(cd overlay && find . -type f -printf '%P\n' | LC_ALL=C sort) >"$share/files"
(cd / && xargs -d '\n' sha256sum <"$share/files") >"$share/config.sha256"
