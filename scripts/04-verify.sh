#!/usr/bin/env bash
# One-shot end-state check after an IME swap.
# Usage: ./verify.sh [serial] [old.package ...]
set -uo pipefail

SERIAL=""; OLD=()
for a in "$@"; do
    case "$a" in
        *.*) OLD+=("$a") ;;
        *) SERIAL="$a" ;;
    esac
done
ADB=(adb)
[ -n "$SERIAL" ] && ADB=(adb -s "$SERIAL")
"${ADB[@]}" wait-for-device

fail=0
chk() { printf '%-34s %s\n' "$1" "$2"; }

chk "device"        "$("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')"
cur=$("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')
chk "default IME"   "$cur"

enabled=$("${ADB[@]}" shell ime list -s | tr -d '\r' | grep -c .)
chk "enabled IMEs"  "$enabled"
[ "$enabled" -ge 1 ] || { echo "  FAIL: no IME enabled"; fail=1; }

s=$("${ADB[@]}" shell "dumpsys package com.miui.securityinputmethod" 2>/dev/null |
    grep -m1 -oE 'enabled=[0-9]' | cut -d= -f2 | tr -d '\r')
case "$s" in
    2|3) chk "mi secure keyboard" "disabled (enabled=$s)" ;;
    "")  chk "mi secure keyboard" "not installed" ;;
    *)   chk "mi secure keyboard" "ARMED (enabled=$s)"; fail=1 ;;
esac

for p in "${OLD[@]:-}"; do
    [ -z "$p" ] && continue
    n=$("${ADB[@]}" shell "pm list packages | grep -c $p" | tr -d '\r')
    if [ "$n" = "0" ]; then chk "old: $p" "removed"; else chk "old: $p" "STILL PRESENT"; fail=1; fi
done

echo
echo "uid-owner REJECT rules:"
"${ADB[@]}" shell "su -c 'iptables -S OUTPUT | grep uid-owner'" | tr -d '\r' | sed 's/^/  /'

exit "$fail"
