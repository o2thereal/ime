#!/usr/bin/env bash
# 换完输入法之后的一次性终态检查。
# 用法：./步骤4-核验状态.sh [设备序列号] [旧包名 ...]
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
chk() { printf '%-30s %s\n' "$1" "$2"; }

chk "设备"        "$("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')"
cur=$("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')
chk "当前默认输入法" "$cur"

enabled=$("${ADB[@]}" shell ime list -s | tr -d '\r' | grep -c .)
chk "已启用输入法数" "$enabled"
[ "$enabled" -ge 1 ] || { echo "  失败：没有任何启用的输入法"; fail=1; }

s=$("${ADB[@]}" shell "dumpsys package com.miui.securityinputmethod" 2>/dev/null |
    grep -m1 -oE 'enabled=[0-9]' | cut -d= -f2 | tr -d '\r')
case "$s" in
    2|3) chk "小米安全键盘" "已禁用（enabled=$s）" ;;
    "")  chk "小米安全键盘" "未安装" ;;
    *)   chk "小米安全键盘" "仍在武装（enabled=$s）"; fail=1 ;;
esac

for p in "${OLD[@]:-}"; do
    [ -z "$p" ] && continue
    n=$("${ADB[@]}" shell "pm list packages | grep -c $p" | tr -d '\r')
    if [ "$n" = "0" ]; then chk "旧输入法 $p" "已卸载"; else chk "旧输入法 $p" "仍然存在"; fail=1; fi
done

echo
echo "残留的 uid-owner 拒绝规则："
"${ADB[@]}" shell "su -c 'iptables -S OUTPUT | grep uid-owner'" | tr -d '\r' | sed 's/^/  /'

exit "$fail"
