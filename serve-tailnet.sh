#!/usr/bin/env bash
# Serve site/ from this Mac to your tailnet only (OML0066). Run `release` first.
#
#   ./serve-tailnet.sh on    start now, and again after each login
#   ./serve-tailnet.sh off   stop, and remove both again
#
# A small web server listens on this Mac only; `tailscale serve` offers it to your
# own devices over HTTPS. Nothing is offered to the internet (no `funnel`).
set -euo pipefail
cd "$(dirname "$0")"

label=flowers.ophelia.mental-log
plist="$HOME/Library/LaunchAgents/$label.plist"
port=8010
tailscale=$(command -v tailscale || echo /Applications/Tailscale.app/Contents/MacOS/Tailscale)

case "${1:-}" in
  on)
    [ -f site/index.html ] || { echo "site/ is missing: run release first." >&2; exit 1; }
    mkdir -p "$(dirname "$plist")"
    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/python3</string>
    <string>-m</string><string>http.server</string><string>$port</string>
    <string>--bind</string><string>127.0.0.1</string>
    <string>--directory</string><string>$PWD/site</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict>
</plist>
PLIST
    launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$plist"
    "$tailscale" serve --bg "$port"
    ;;
  off)
    "$tailscale" serve --https=443 off || true
    launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    rm -f "$plist"
    echo "Stopped serving."
    ;;
  *)
    echo "usage: $0 on|off" >&2
    exit 2
    ;;
esac
