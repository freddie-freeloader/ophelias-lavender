#!/usr/bin/env bash
# Serve site/ and the shared garden from this Mac to your tailnet only (OML0066,
# OML0068). Run `release` and `garden-build` first.
#
#   ./serve-tailnet.sh on    start now, and again after each login
#   ./serve-tailnet.sh on ~/Maildir    the same, and let the app read that mail
#   ./serve-tailnet.sh off   stop, and remove both again
#
# The garden server (jmap-stub/src/bin/garden.rs) listens on this Mac only;
# `tailscale serve` offers it to your own devices over HTTPS. Nothing is offered
# to the internet (no `funnel`). `off` leaves the garden where it is.
set -euo pipefail
cd "$(dirname "$0")"

label=flowers.ophelia.mental-log
plist="$HOME/Library/LaunchAgents/$label.plist"
port=8010
built=jmap-stub/target/release/garden
# Outside the repository, so `release` and `git clean` never touch the garden.
home="$HOME/Library/Application Support/mental-log"
tailscale=$(command -v tailscale || echo /Applications/Tailscale.app/Contents/MacOS/Tailscale)

case "${1:-}" in
  on)
    [ -f site/index.html ] || { echo "site/ is missing: run release first." >&2; exit 1; }
    [ -x "$built" ] || { echo "The server is missing: run garden-build first." >&2; exit 1; }
    # Mail is offered only when its folder is named, each time `on` is run.
    maildir=""
    if [ -n "${2:-}" ]; then
      maildir=$(cd "$2" 2>/dev/null && pwd) || { echo "There is no folder $2." >&2; exit 1; }
    fi
    mkdir -p "$(dirname "$plist")" "$home/garden"
    cp "$built" "$home/garden-server.new"
    # Use the system's libiconv, so the copy outlives a Nix clean-up.
    for library in $(otool -L "$home/garden-server.new" | awk '/\/nix\/store.*libiconv/ { print $1 }'); do
      install_name_tool -change "$library" /usr/lib/libiconv.2.dylib "$home/garden-server.new"
    done
    codesign --force --sign - "$home/garden-server.new"
    mv "$home/garden-server.new" "$home/garden-server"
    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>$home/garden-server</string>
    <string>$PWD/site</string>
    <string>$home/garden</string>
    <string>$port</string>
    <string>$maildir</string>
  </array>
  <key>StandardErrorPath</key><string>$home/garden.log</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict>
</plist>
PLIST
    launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$plist"
    "$tailscale" serve --bg "$port"
    if [ -n "$maildir" ]; then
      echo "Your devices can also read the mail in $maildir."
    else
      echo "No mail is offered."
    fi
    ;;
  off)
    "$tailscale" serve --https=443 off || true
    launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    rm -f "$plist"
    echo "Stopped serving."
    ;;
  *)
    echo "usage: $0 on [maildir]|off" >&2
    exit 2
    ;;
esac
