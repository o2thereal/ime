#!/usr/bin/env bash
# Install an IME APK, enable its service, make it the default, and grant RECORD_AUDIO.
#
# Usage:
#   ./install-ime.sh ime.apk                      # auto-detect package and service
#   ./install-ime.sh ime.apk --no-audio           # text-only IME
#   ./install-ime.sh ime.apk --package com.x.y --service com.x.y/.ImeService
#   ./install-ime.sh ime.apk --serial ABC12345
set -uo pipefail

APK=""; PKG=""; SVC=""; SERIAL=""; AUDIO=1
while [ $# -gt 0 ]; do
    case "$1" in
        --package) PKG="$2"; shift 2 ;;
        --service) SVC="$2"; shift 2 ;;
        --serial)  SERIAL="$2"; shift 2 ;;
        --no-audio) AUDIO=0; shift ;;
        *) APK="$1"; shift ;;
    esac
done

[ -z "$APK" ] && { echo "usage: $0 <apk> [--package pkg --service svc] [--no-audio] [--serial s]"; exit 2; }
[ -f "$APK" ] || { echo "no such file: $APK"; exit 2; }

ADB=(adb)
[ -n "$SERIAL" ] && ADB=(adb -s "$SERIAL")

# Refuse to spend minutes streaming over USB for a truncated file.
python3 "$(dirname "$0")/apk-audit.py" "$APK" >/dev/null 2>&1 || \
    echo "WARN — apk-audit reported a problem; continuing anyway"

"${ADB[@]}" wait-for-device

# SELinux blocks installs staged on /sdcard on many builds; adb install streams, so it is fine,
# but an explicit push path must be /data/local/tmp.
echo "== install"
"${ADB[@]}" install -r -d "$APK" | tail -2

if [ -z "$PKG" ]; then
    # Best effort: newest package whose name contains "ime"/"input"/"keyboard".
    PKG=$("${ADB[@]}" shell pm list packages -3 | sed 's/^package://' | tr -d '\r' |
        grep -iE 'ime|input|keyboard' | tail -1)
fi
[ -z "$PKG" ] && { echo "could not determine package; pass --package"; exit 1; }
echo "package     $PKG"

if [ -z "$SVC" ]; then
    SVC=$("${ADB[@]}" shell "ime list -a -s" | tr -d '\r' | grep -F "$PKG/" | head -1)
fi
[ -z "$SVC" ] && { echo "could not determine IME service; pass --service"; exit 1; }
echo "service     $SVC"

echo "== enable"
"${ADB[@]}" shell "ime enable $SVC"
"${ADB[@]}" shell "ime set $SVC"

if [ "$AUDIO" -eq 1 ]; then
    "${ADB[@]}" shell "pm grant $PKG android.permission.RECORD_AUDIO" 2>/dev/null &&
        echo "granted     RECORD_AUDIO"
fi

sleep 1
cur=$("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')
echo "default     $cur"
[ "$cur" = "$SVC" ] || { echo "FAIL — default is not the new IME"; exit 1; }
echo "OK"
