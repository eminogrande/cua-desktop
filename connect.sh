#!/usr/bin/env bash
# Open the active Cua session through OpenSSH or Tailscale SSH.
set -euo pipefail
if [[ $# != 1 || ! $1 =~ ^[[:alnum:]][[:alnum:]._-]*$ ]]; then
    echo "Usage: bash connect.sh cua-thinkpad" >&2
    exit 2
fi
host=$1
exec ssh -T -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
    -L 127.0.0.1:3211:127.0.0.1:3211 \
    -L 127.0.0.1:6080:127.0.0.1:6080 "cua@$host" 'set -e
    curl -fsS --max-time 10 http://127.0.0.1:3211/health >/dev/null
    curl -fsS --max-time 10 http://127.0.0.1:6080/vnc.html >/dev/null
    echo "Cua Desktop is connected. Keep this terminal open."
    echo "Cua endpoint    http://127.0.0.1:3211"
    echo "Remote desktop  http://127.0.0.1:6080/vnc.html?autoconnect=true"
    echo "Press Ctrl+C to disconnect."
    cat >/dev/null'
