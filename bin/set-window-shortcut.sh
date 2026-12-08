#!/bin/bash
# Sets macOS "Move focus to next window" (symbolic hotkey 27) to ⌘ + keycode 50 with no
# character stored, so macOS matches it by key, in every keyboard layout.
#
# System Settings records the character too ("`", 96). macOS then matches by character,
# and Turkish-QWERTY-PC has no key that types "`", so the shortcut never fires there.
# Re-run this script after changing the shortcut in System Settings.
set -euo pipefail

defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 27 \
    "<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>50</integer><integer>1048576</integer></array><key>type</key><string>standard</string></dict></dict>"

# Applies keyboard shortcut changes without logging out.
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

echo "Move focus to next window: ⌘ + keycode 50, layout-independent"
