#!/usr/bin/env bash
# 彻底卸载一个输入法，并证明它真的没了。
#
# 两道闸：
#   - 目标是系统当前默认输入法时拒绝执行（那会让设备没有任何键盘）
#   - 目标是设备上唯一启用的输入法时拒绝执行
#   - 卸载完成后列出残留的 uid-owner 防火墙规则（UID 会被系统回收给下一个应用）
#
# 用法：./步骤3-卸载旧输入法.sh <包名> [--序列号 序列号] [--强制]
set -uo pipefail

PKG="${1:-}"; SERIAL=""; FORCE=0
shift || true
while [ $# -gt 0 ]; do
    case "$1" in
        --序列号|--serial) SERIAL="$2"; shift 2 ;;
        --强制|--force)    FORCE=1; shift ;;
        *) shift ;;
    esac
done
[ -z "$PKG" ] && { echo "用法：$0 <包名> [--序列号 序列号] [--强制]"; exit 2; }

ADB=(adb)
[ -n "$SERIAL" ] && ADB=(adb -s "$SERIAL")
"${ADB[@]}" wait-for-device

"${ADB[@]}" shell "pm list packages | grep -qx package:$PKG" || { echo "未安装：$PKG"; exit 0; }

cur=$("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')
case "$cur" in
    "$PKG"/*)
        if [ "$FORCE" -eq 0 ]; then
            echo "已拒绝：$PKG 就是当前默认输入法。先把替代品装好并设为默认，"
            echo "如果你确实想让设备裸奔，再加 --强制。"
            exit 1
        fi ;;
esac

enabled_count=$("${ADB[@]}" shell ime list -s | tr -d '\r' | grep -c . )
if [ "$enabled_count" -le 1 ] && [ "$FORCE" -eq 0 ]; then
    echo "已拒绝：设备上只剩这一个启用的输入法（$PKG）了。"
    exit 1
fi

# 安装位置决定卸载方式。
path=$("${ADB[@]}" shell "pm path $PKG" 2>/dev/null | head -1 | tr -d '\r')
echo "安装位置    $path"
case "$path" in
    /system/*)
        echo "警告 —— 它在系统分区上，root 卸载也扛不住 OTA 更新。"
        echo "       这个包退化为用户级卸载。"
        "${ADB[@]}" shell "su -c 'pm uninstall --user 0 $PKG'" ;;
    *)
        "${ADB[@]}" shell "su -c 'pm uninstall $PKG'" ;;
esac

sleep 1
echo "== 四项残留核验"
n=$("${ADB[@]}" shell "pm list packages | grep -c $PKG" | tr -d '\r')
p=$("${ADB[@]}" shell "pm path $PKG" | tr -d '\r')
d=$("${ADB[@]}" shell "su -c 'ls -d /data/data/$PKG /data/app/*/$PKG* 2>/dev/null | wc -l'" | tr -d '\r')
echo "包列表计数  $n"
echo "pm path     ${p:-<空>}"
echo "数据目录数  $d"
echo "当前默认    $("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')"

[ "$n" = "0" ] && [ -z "$p" ] && [ "$d" = "0" ] && echo "通过 —— 已彻底卸载" || { echo "失败 —— 还有残留"; exit 1; }

echo
echo "== 残留的防火墙规则（UID 会被回收，凡是指向这个应用的全部删掉）"
"${ADB[@]}" shell "su -c 'iptables -S OUTPUT | grep uid-owner'" | tr -d '\r'
