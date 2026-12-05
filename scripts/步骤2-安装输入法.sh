#!/usr/bin/env bash
# 安装输入法 APK，启用它的服务，设为默认，并按需授予录音权限。
#
# 用法：
#   ./步骤2-安装输入法.sh 输入法.apk                      # 自动识别包名与服务名
#   ./步骤2-安装输入法.sh 输入法.apk --不授权录音          # 纯文字输入法
#   ./步骤2-安装输入法.sh 输入法.apk --包名 com.x.y --服务 com.x.y/.ImeService
#   ./步骤2-安装输入法.sh 输入法.apk --序列号 ABC12345
set -uo pipefail

APK=""; PKG=""; SVC=""; SERIAL=""; AUDIO=1
while [ $# -gt 0 ]; do
    case "$1" in
        --包名|--package)     PKG="$2"; shift 2 ;;
        --服务|--service)     SVC="$2"; shift 2 ;;
        --序列号|--serial)    SERIAL="$2"; shift 2 ;;
        --不授权录音|--no-audio) AUDIO=0; shift ;;
        *) APK="$1"; shift ;;
    esac
done

[ -z "$APK" ] && { echo "用法：$0 <apk> [--包名 包 --服务 服务] [--不授权录音] [--序列号 序列号]"; exit 2; }
[ -f "$APK" ] || { echo "文件不存在：$APK"; exit 2; }

ADB=(adb)
[ -n "$SERIAL" ] && ADB=(adb -s "$SERIAL")

# 先体检，别为一个残缺文件白等几分钟的 USB 传输。
python3 "$(dirname "$0")/apk审计.py" "$APK" >/dev/null 2>&1 || \
    echo "警告 —— apk审计.py 报告了问题，仍然继续安装"

"${ADB[@]}" wait-for-device

# 很多版本上 SELinux 会拒绝从 /sdcard 安装；adb install 是流式传输所以不受影响，
# 但如果你自己 push，目标必须是 /data/local/tmp。
echo "== 安装"
"${ADB[@]}" install -r -d "$APK" | tail -2

if [ -z "$PKG" ]; then
    # 尽力而为：取包名里含 ime / input / keyboard 的最后一个第三方包。
    PKG=$("${ADB[@]}" shell pm list packages -3 | sed 's/^package://' | tr -d '\r' |
        grep -iE 'ime|input|keyboard' | tail -1)
fi
[ -z "$PKG" ] && { echo "无法判断包名，请用 --包名 指定"; exit 1; }
echo "包名        $PKG"

if [ -z "$SVC" ]; then
    SVC=$("${ADB[@]}" shell "ime list -a -s" | tr -d '\r' | grep -F "$PKG/" | head -1)
fi
[ -z "$SVC" ] && { echo "无法判断输入法服务名，请用 --服务 指定"; exit 1; }
echo "服务名      $SVC"

echo "== 启用并设为默认"
"${ADB[@]}" shell "ime enable $SVC"
"${ADB[@]}" shell "ime set $SVC"

if [ "$AUDIO" -eq 1 ]; then
    "${ADB[@]}" shell "pm grant $PKG android.permission.RECORD_AUDIO" 2>/dev/null &&
        echo "已授权      RECORD_AUDIO（录音）"
fi

sleep 1
cur=$("${ADB[@]}" shell settings get secure default_input_method | tr -d '\r')
echo "当前默认    $cur"
[ "$cur" = "$SVC" ] || { echo "失败 —— 默认输入法没有指向新装的那个"; exit 1; }
echo "通过"
