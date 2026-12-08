#!/bin/bash
# Removes both keymapper LaunchAgents and clears the mapping from the Lofree.
# The Accessibility entry for cmd-section-agent stays in System Settings until removed there.
set -uo pipefail

DOMAIN="gui/$(id -u)"
for label in com.elcano.keymapper com.elcano.keymapper.cmd-section; do
    launchctl bootout "$DOMAIN/$label" 2>/dev/null
    rm -f "$HOME/Library/LaunchAgents/$label.plist"
    echo "Removed $label"
done

/usr/bin/hidutil property --matching '{"VendorID":14477,"ProductID":40}' --set '{"UserKeyMapping":[]}' >/dev/null
echo "Cleared the Lofree key mapping."
