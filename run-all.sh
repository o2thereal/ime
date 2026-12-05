#!/usr/bin/env bash
# Run the full IME swap, stopping at the first failure.
# Usage: ./run-all.sh <new-ime.apk> <old.package> [serial]
set -uo pipefail

APK="${1:-}"; OLD="${2:-}"; SERIAL="${3:-}"
[ -z "$APK" ] || [ -z "$OLD" ] && {
    echo "usage: $0 <new-ime.apk> <old.package> [serial]"; echo
    echo "example: $0 CyIME.apk com.baidu.input_mi ABC12345"; exit 2; }

S="$(dirname "$0")/scripts"
SER=(); [ -n "$SERIAL" ] && SER=(--serial "$SERIAL")

step() { echo; echo "===== $1"; }

step "1/4  disarm MIUI secure keyboard"
bash "$S/01-disable-secure-keyboard.sh" "${SER[@]:-}" || exit 1

step "2/4  install new IME and make it default"
bash "$S/02-install-ime.sh" "$APK" "${SER[@]:-}" || exit 1

step "3/4  uninstall old IME ($OLD)"
bash "$S/03-uninstall-ime.sh" "$OLD" "${SER[@]:-}" || exit 1

step "4/4  verify end state"
bash "$S/04-verify.sh" "${SER[@]:-}" "$OLD" || exit 1

echo
echo "done."
