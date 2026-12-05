#!/usr/bin/env bash
# 盘点一台已连接设备上的所有输入法：启用状态、安装位置、当前默认。
# 用法：./列出输入法.sh [设备序列号]
set -uo pipefail

ADB=(adb)
[ "${1:-}" ] && ADB=(adb -s "$1")

"${ADB[@]}" wait-for-device
echo "设备          $("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')"
echo "当前默认      $("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')"
echo

echo "== 已安装的输入法类包"
"${ADB[@]}" shell pm list packages | sed 's/^package://' | tr -d '\r' |
    grep -iE 'input|ime|keyboard' | sort | while read -r pkg; do
        [ -z "$pkg" ] && continue
        path=$("${ADB[@]}" shell "pm path $pkg" 2>/dev/null | head -1 | tr -d '\r')
        enabled=$("${ADB[@]}" shell "dumpsys package $pkg" 2>/dev/null |
            grep -m1 -oE 'enabled=[0-9]' | cut -d= -f2 | tr -d '\r')
        where="系统分区"
        case "$path" in /data/app/*) where="数据分区（可彻底删）" ;; esac
        case "$enabled" in
            0) state="DEFAULT（仍武装）" ;;
            1) state="已启用" ;;
            2) state="已禁用" ;;
            3) state="用户级禁用" ;;
            4) state="用一次就复活" ;;
            *) state="未知" ;;
        esac
        printf '  %-42s %-16s %s\n' "$pkg" "$state" "$where"
    done

echo
echo "== 已启用的输入法服务（ime list -s）"
"${ADB[@]}" shell ime list -s | tr -d '\r'
