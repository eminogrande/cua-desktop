#!/bin/bash
# GitHub Releases limits each asset to less than 2 GiB.
set -euo pipefail
cd "$(dirname "$0")/../dist"
sha256sum -c SHA256SUMS
mkdir -p ../build/assets
for file in cua-desktop-24.04-amd64.{qcow2,raw.zst}; do
    split -b 1800M -d -a 3 "$file" "../build/assets/$file.part-"
    cat "../build/assets/$file.part-"* | cmp - "$file"
done
cp SHA256SUMS upstream.lock packages.tsv ../build/assets/
(cd ../build/assets && sha256sum ./*.part-* > PARTS.sha256)
