#!/usr/bin/env bash
# Permanently disarm the MIUI/HyperOS secure keyboard (com.miui.securityinputmethod).
#
# It is invoked by password fields regardless of the selected IME, so it must be disabled at
# package level. `pm disable-user` often reports success while leaving enabled=0; this script
# escalates to `pm disable` and refuses to exit 0 until dumpsys says DISABLED_USER (3).
#
# Usage: ./disable-secure-keyboard.sh [serial]
set -uo pipefail

PKG=com.miui.securityinputmethod
ADB=(adb)
[ "${1:-}" ] && ADB=(adb -s "$1")

"${ADB[@]}" wait-for-device

if ! "${ADB[@]}" shell "pm list packages | grep -qx package:$PKG"; then
    echo "not present: $PKG (nothing to do)"
    exit 0
fi

state() {
    "${ADB[@]}" shell "dumpsys package $PKG" 2>/dev/null |
        grep -m1 -oE 'enabled=[0-9]' | cut -d= -f2 | tr -d '\r'
}

echo "before: enabled=$(state)"

"${ADB[@]}" shell "su -c 'pm disable --user 0 $PKG'" >/dev/null 2>&1
"${ADB[@]}" shell "su -c 'pm disable $PKG'" >/dev/null 2>&1
sleep 1

s=$(state)
echo "after:  enabled=${s:-unknown}"

case "$s" in
    3) echo "OK — DISABLED_USER, the secure keyboard can no longer be summoned"; exit 0 ;;
    2) echo "OK — DISABLED"; exit 0 ;;
    4) echo "WARN — DISABLED_UNTIL_USED: it will re-arm on first use"; exit 1 ;;
    *) echo "FAIL — still armed (enabled=${s:-?}); retry from a root adb shell"; exit 1 ;;
esac
