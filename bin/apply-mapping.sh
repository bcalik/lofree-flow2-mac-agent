#!/bin/bash
# Applies the Lofree Flow 2 brightness-key mapping when the keyboard is attached.
#
# The Lofree sends the standard HID Consumer codes "Display Brightness Increment/Decrement"
# (page 0x0C, usages 0x6F/0x70). macOS routes those to the built-in display, so with the
# MacBook lid closed they do nothing. Apple keyboards (Magic Keyboard) send Apple vendor
# usages 0xFF01/0x20 and 0xFF01/0x21 instead, which macOS applies to the external Apple
# display. This maps the Lofree's codes to the Apple ones, for the Lofree only.
#
# hidutil mappings are lost on reboot/logout and when the keyboard is re-plugged, so the
# LaunchAgent runs this at login and every 10 seconds. It is idempotent: it does nothing
# when the keyboard is absent or the mapping is already in place.
#
# Note: --set replaces any other UserKeyMapping entries on the Lofree.

set -u

HIDUTIL=/usr/bin/hidutil

# Lofree Flow 2 for Mac (84 keys) over USB. Bluetooth / 2.4 GHz may report other IDs.
MATCH='{"VendorID":14477,"ProductID":40}'

# Usage values are (usagePage << 32) | usage.
SRC_BRIGHTNESS_UP=0xC0000006F       # Consumer 0x6F: Display Brightness Increment (F2)
SRC_BRIGHTNESS_DOWN=0xC00000070     # Consumer 0x70: Display Brightness Decrement (F1)
DST_BRIGHTNESS_UP=0xFF0100000020    # Apple vendor keyboard page 0xFF01, usage 0x20
DST_BRIGHTNESS_DOWN=0xFF0100000021  # Apple vendor keyboard page 0xFF01, usage 0x21

MAPPING="{\"UserKeyMapping\":[{\"HIDKeyboardModifierMappingSrc\":$SRC_BRIGHTNESS_UP,\"HIDKeyboardModifierMappingDst\":$DST_BRIGHTNESS_UP},{\"HIDKeyboardModifierMappingSrc\":$SRC_BRIGHTNESS_DOWN,\"HIDKeyboardModifierMappingDst\":$DST_BRIGHTNESS_DOWN}]}"

current=$("$HIDUTIL" property --matching "$MATCH" --get UserKeyMapping 2>/dev/null)

# One "UserKeyMapping" line per matching HID service; none means the keyboard is not attached.
services=$(grep -c 'UserKeyMapping' <<<"$current")
[ "$services" -eq 0 ] && exit 0

# hidutil prints values in decimal.
applied=$(grep -c "MappingDst = $((DST_BRIGHTNESS_UP));" <<<"$current")
[ "$applied" -ge "$services" ] && exit 0

if "$HIDUTIL" property --matching "$MATCH" --set "$MAPPING" >/dev/null; then
    echo "$(date '+%F %T') mapping applied to $services Lofree HID service(s)"
else
    echo "$(date '+%F %T') hidutil could not apply the mapping" >&2
    exit 1
fi
