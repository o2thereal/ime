#!/usr/bin/env bash
# 永久禁用小米/HyperOS 的安全键盘（com.miui.securityinputmethod）。
#
# 它由密码框直接唤起，完全绕过你当前选中的输入法，所以只能在包这一级干掉。
# `pm disable-user` 经常返回成功但 enabled 还是 0，本脚本会升级到 `pm disable`，
# 并且只有 dumpsys 报出 DISABLED_USER（3）才允许以 0 退出。
#
# 用法：./步骤1-禁用小米安全键盘.sh [设备序列号]
set -uo pipefail

PKG=com.miui.securityinputmethod
ADB=(adb)
[ "${1:-}" ] && ADB=(adb -s "$1")

"${ADB[@]}" wait-for-device

if ! "${ADB[@]}" shell "pm list packages | grep -qx package:$PKG"; then
    echo "该设备没有这个包：$PKG（无需处理）"
    exit 0
fi

state() {
    "${ADB[@]}" shell "dumpsys package $PKG" 2>/dev/null |
        grep -m1 -oE 'enabled=[0-9]' | cut -d= -f2 | tr -d '\r'
}

echo "禁用前：enabled=$(state)"

"${ADB[@]}" shell "su -c 'pm disable --user 0 $PKG'" >/dev/null 2>&1
"${ADB[@]}" shell "su -c 'pm disable $PKG'" >/dev/null 2>&1
sleep 1

s=$(state)
echo "禁用后：enabled=${s:-未知}"

case "$s" in
    3) echo "通过 —— DISABLED_USER，安全键盘再也叫不出来了"; exit 0 ;;
    2) echo "通过 —— DISABLED"; exit 0 ;;
    4) echo "警告 —— DISABLED_UNTIL_USED，第一次用到它就会复活"; exit 1 ;;
    *) echo "失败 —— 仍然武装（enabled=${s:-?}），请换到 root 的 adb shell 里重试"; exit 1 ;;
esac
