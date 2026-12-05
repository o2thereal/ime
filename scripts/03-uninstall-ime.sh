#!/usr/bin/env bash
# Fully uninstall an IME and prove it is gone.
#
# Guard rails:
#   - refuses if the target is still the system default (you would leave the device without a keyboard)
#   - refuses if it is the only enabled IME
#   - after removal, lists leftover uid-owner firewall rules (UIDs get recycled after uninstall)
#
# Usage: ./uninstall-ime.sh <package> [--serial s] [--force]
set -uo pipefail

PKG="${1:-}"; SERIAL=""; FORCE=0
shift || true
while [ $# -gt 0 ]; do
    case "$1" in
        --serial) SERIAL="$2"; shift 2 ;;
        --force)  FORCE=1; shift ;;
        *) shift ;;
    esac
done
[ -z "$PKG" ] && { echo "usage: $0 <package> [--serial s] [--force]"; exit 2; }

ADB=(adb)
[ -n "$SERIAL" ] && ADB=(adb -s "$SERIAL")
"${ADB[@]}" wait-for-device

"${ADB[@]}" shell "pm list packages | grep -qx package:$PKG" || { echo "not installed: $PKG"; exit 0; }

cur=$("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')
case "$cur" in
    "$PKG"/*)
        if [ "$FORCE" -eq 0 ]; then
            echo "REFUSING: $PKG is the current default IME. Install and select a replacement first,"
            echo "or rerun with --force if you really intend to leave the device keyboard-less."
            exit 1
        fi ;;
esac

enabled_count=$("${ADB[@]}" shell ime list -s | tr -d '\r' | grep -c . )
if [ "$enabled_count" -le 1 ] && [ "$FORCE" -eq 0 ]; then
    echo "REFUSING: only one enabled IME left on the device ($PKG)."
    exit 1
fi

# Location decides the removal strategy.
path=$("${ADB[@]}" shell "pm path $PKG" 2>/dev/null | head -1 | tr -d '\r')
echo "path        $path"
case "$path" in
    /system/*)
        echo "WARN — lives on the system partition; a root uninstall will not persist across OTA."
        echo "       Falling back to user-level removal for this package."
        "${ADB[@]}" shell "su -c 'pm uninstall --user 0 $PKG'" ;;
    *)
        "${ADB[@]}" shell "su -c 'pm uninstall $PKG'" ;;
esac

sleep 1
echo "== verify"
n=$("${ADB[@]}" shell "pm list packages | grep -c $PKG" | tr -d '\r')
p=$("${ADB[@]}" shell "pm path $PKG" | tr -d '\r')
d=$("${ADB[@]}" shell "su -c 'ls -d /data/data/$PKG /data/app/*/$PKG* 2>/dev/null | wc -l'" | tr -d '\r')
echo "packages    $n"
echo "pm path     ${p:-<empty>}"
echo "dirs        $d"
echo "default     $("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')"

[ "$n" = "0" ] && [ -z "$p" ] && [ "$d" = "0" ] && echo "OK — fully removed" || { echo "FAIL — residue remains"; exit 1; }

echo
echo "== leftover firewall rules (UIDs are recycled; delete any that pointed at this app)"
"${ADB[@]}" shell "su -c 'iptables -S OUTPUT | grep uid-owner'" | tr -d '\r'
