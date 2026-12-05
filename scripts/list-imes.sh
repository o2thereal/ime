#!/usr/bin/env bash
# Inventory every IME on a connected device: enabled state, install path, current default.
# Usage: ./list-imes.sh [serial]
set -uo pipefail

ADB=(adb)
[ "${1:-}" ] && ADB=(adb -s "$1")

"${ADB[@]}" wait-for-device
echo "device      $("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')"
echo "default     $("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')"
echo

echo "== installed input-method packages"
"${ADB[@]}" shell pm list packages | sed 's/^package://' | tr -d '\r' |
    grep -iE 'input|ime|keyboard' | sort | while read -r pkg; do
        [ -z "$pkg" ] && continue
        path=$("${ADB[@]}" shell "pm path $pkg" 2>/dev/null | head -1 | tr -d '\r')
        enabled=$("${ADB[@]}" shell "dumpsys package $pkg" 2>/dev/null |
            grep -m1 -oE 'enabled=[0-9]' | cut -d= -f2 | tr -d '\r')
        removable="system"
        case "$path" in /data/app/*) removable="data(removable)" ;; esac
        case "$enabled" in
            0) state="DEFAULT(armed)" ;;
            1) state="ENABLED" ;;
            2) state="DISABLED" ;;
            3) state="DISABLED_USER" ;;
            4) state="DISABLED_UNTIL_USED" ;;
            *) state="?" ;;
        esac
        printf '  %-42s %-12s %s\n' "$pkg" "$state" "$removable"
    done

echo
echo "== enabled IME services (ime list -s)"
"${ADB[@]}" shell ime list -s | tr -d '\r'
