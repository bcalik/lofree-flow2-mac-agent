#!/bin/bash
# Installs (or reinstalls) the keymapper LaunchAgents for the current user:
#   com.elcano.keymapper              Lofree brightness mapping (bin/apply-mapping.sh, every 10 s)
#   com.elcano.keymapper.cmd-section  ⌘§ → ⌘` rewrite (agent/cmd-section-agent.swift, always running)
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
AGENTS="$HOME/Library/LaunchAgents"
LOG="$HOME/Library/Logs/keymapper.log"
DOMAIN="gui/$(id -u)"
SCRIPT="$DIR/bin/apply-mapping.sh"
AGENT_SRC="$DIR/agent/cmd-section-agent.swift"
AGENT_BIN="$DIR/build/cmd-section-agent"

mkdir -p "$AGENTS" "$HOME/Library/Logs" "$DIR/build"
chmod +x "$SCRIPT"

# A rebuilt binary has a new signature and needs Accessibility permission again,
# so only build when the source is newer than the binary.
if [ ! -x "$AGENT_BIN" ] || [ "$AGENT_SRC" -nt "$AGENT_BIN" ]; then
    echo "Building $AGENT_BIN"
    swiftc -O -o "$AGENT_BIN" "$AGENT_SRC"
fi

install_agent() {
    local label=$1
    local plist="$AGENTS/$label.plist"
    sed -e "s#__SCRIPT__#$SCRIPT#g" -e "s#__AGENT__#$AGENT_BIN#g" -e "s#__LOG__#$LOG#g" \
        "$DIR/launchd/$label.plist" > "$plist"
    plutil -lint "$plist" >/dev/null

    # Reload if already installed; bootout finishes asynchronously, so wait for it.
    if launchctl print "$DOMAIN/$label" >/dev/null 2>&1; then
        launchctl bootout "$DOMAIN/$label" || true
        for _ in $(seq 1 50); do
            launchctl print "$DOMAIN/$label" >/dev/null 2>&1 || break
            sleep 0.1
        done
    fi
    launchctl bootstrap "$DOMAIN" "$plist"
    echo "Installed: $plist"
}

install_agent com.elcano.keymapper
install_agent com.elcano.keymapper.cmd-section

echo "Log: $LOG"
echo
echo "cmd-section-agent needs Accessibility permission:"
echo "  System Settings → Privacy & Security → Accessibility → cmd-section-agent"
