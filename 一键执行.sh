#!/usr/bin/env bash
# 一次跑完整个换输入法流程，第一处失败就停。
# 用法：./一键执行.sh <新输入法.apk> <旧包名> [设备序列号]
set -uo pipefail

APK="${1:-}"; OLD="${2:-}"; SERIAL="${3:-}"
[ -z "$APK" ] || [ -z "$OLD" ] && {
    echo "用法：$0 <新输入法.apk> <旧包名> [设备序列号]"; echo
    echo "示例：$0 输入法.apk com.baidu.input_mi ABC12345"; exit 2; }

S="$(dirname "$0")/scripts"
SER=(); [ -n "$SERIAL" ] && SER=(--序列号 "$SERIAL")

step() { echo; echo "===== $1"; }

step "第 1/4 步  解除小米安全键盘"
bash "$S/步骤1-禁用小米安全键盘.sh" "${SER[@]:-}" || exit 1

step "第 2/4 步  安装新输入法并设为默认"
bash "$S/步骤2-安装输入法.sh" "$APK" "${SER[@]:-}" || exit 1

step "第 3/4 步  卸载旧输入法（$OLD）"
bash "$S/步骤3-卸载旧输入法.sh" "$OLD" "${SER[@]:-}" || exit 1

step "第 4/4 步  核验终态"
bash "$S/步骤4-核验状态.sh" "${SER[@]:-}" "$OLD" || exit 1

echo
echo "全部完成。"
