---
name: android-ime-switch
description: "在已 root 的安卓设备上安全地换掉输入法：先永久禁用小米安全键盘，再从 GitHub / ModelScope 装新输入法并设为默认，最后用 root 彻底卸载旧输入法，全过程不让设备落到没有键盘的状态。适用于：换输入法、装输入法、卸载输入法、禁用小米安全键盘、去遥测输入法、MIUI/HyperOS/红米/POCO 上替换输入法，以及核查某个输入法 APK 有没有遥测或广告 SDK。"
license: MIT
compatibility: "需要 adb 与已 root 的设备（Magisk 或 KernelSU），彻底卸载与禁用安全键盘都依赖 root。主环境是 Windows + MSYS/git-bash，POSIX shell 只需微调路径。APK 审计脚本需要 Python 3.9 以上。"
metadata:
  version: "1.0"
  verified_device: "Redmi K70（23013RK75C），MIUI/HyperOS，Magisk，USB 连接 adb"
  verified_on: "2026-12-05"
---

# 安卓输入法替换

这件事分三段，而且**顺序不能换**：

```
禁用安全键盘  ->  装新输入法  ->  设为默认  ->  卸载旧输入法  ->  核验
```

绝对不要先卸载旧输入法。在 MIUI 上，如果安全键盘还武装着、设备上又没有任何启用的输入法，
下一个输入框会直接把安全键盘叫出来，你就失去了打字能力——包括重装时可能需要输入的那个密码。

## 装什么：推荐 CyIME

流程本身与具体输入法无关，但**推荐并已实测**的是这个开源项目：

- 源码：<https://github.com/Cyletix/CyIME>
- 官网：<https://cyletix.github.io/CyIME/>
- 最新发行版：<https://github.com/Cyletix/CyIME/releases/latest>
- 国内下载镜像：<https://www.modelscope.cn/models/Cyletix/cyime-model>

GPL-3.0、无统计 SDK、无广告、语音/手写/OCR 全本地、源码可编出无 `INTERNET` 权限的离线版。
具体版本号、摘要、实测速度和模型目录见 `references/cyime实测记录.md`。
如果你要装的不是它，把下面命令里的 APK 换成你的文件即可，其余步骤完全一致。

## 第 0 步 —— 先摸底（每次都要做）

```bash
adb devices -l
adb shell settings get secure default_input_method
adb shell ime list -s                       # 只有已启用的输入法才会出现在这里
adb shell pm list packages | grep -iE 'input|ime'
adb shell su -c 'pm path <包名>'             # /data/app = 可彻底删；/system = 只能用 --user 0 或模块
```

把当前默认输入法那串记下来，那就是你的回滚目标。

相信任何结论之前，先把三种「卸载」分清楚：

| 状态 | 命令 | 真实情况 |
|---|---|---|
| 用户级卸载 | `pm uninstall --user 0 <包名>` | APK 还在 /system，包名还在列表里 |
| 彻底卸载 | `su -c 'pm uninstall <包名>'` | /data/app 下的 APK 没了，数据也没了 |
| 禁用 | `pm disable-user <包名>` | 还装着，列表里照样有 |

预装输入法里，装在 `/data/app` 的那种（厂商以补丁形式安装的，比如 `com.baidu.input_mi`）
**可以用 root 彻底删掉**。装在 `/system/app` 的删不掉——只能禁用并藏起来。

## 第 1 步 —— 永久禁用小米安全键盘

包名是 `com.miui.securityinputmethod`。它由密码框直接唤起
（`autofillHints: password`、`TextInputType.visiblePassword`），并且**完全绕过**你当前选中的输入法，
所以只能在包这一级干掉它，按应用逐个处理没有用。

```bash
adb shell su -c 'pm disable --user 0 com.miui.securityinputmethod'
adb shell dumpsys package com.miui.securityinputmethod | grep -m1 enabled
```

要看状态数字，不要看退出码：

| `enabled=` | 含义 |
|---|---|
| `0` | DEFAULT —— 仍然武装 |
| `1` | ENABLED |
| `2` | DISABLED |
| `3` | DISABLED_USER —— 这才是你要的结果 |
| `4` | DISABLED_UNTIL_USED —— 第一次用到就会复活 |

`pm disable-user` 很经常打印 `new state: default` 然后什么也没做。要用 `pm disable`，
再到 `dumpsys` 里确认 `enabled=3`。

## 第 2 步 —— 安装新输入法

### 先挑下载源

从国内网络拉 GitHub release 附件是最慢的路。ModelScope 镜像字节完全一样，通常快 10–30 倍。
先读发布清单，拿到确切文件名、大小和摘要：

```bash
curl -s "https://www.modelscope.cn/api/v1/models/<组织>/<仓库>?Revision=master&FilePath=app/releases.json"
# 然后下载
curl -L -o 输入法.apk "https://www.modelscope.cn/models/<组织>/<仓库>/resolve/master/app/<版本>/<文件名>.apk"
```

如果本机有代理（Clash 一般是 7890 或 7897），要么绕开、要么显式指定。走不通的路由直连 GitHub
会返回 `code=000`；而 `HTTPS_PROXY` 指着一个已经关掉的端口时，`gh` 报的是 `unexpected EOF`，
不是网络错误，很容易判断错方向：

```bash
curl --noproxy '*' ...                                        # 绕开配错的代理
curl -x http://127.0.0.1:7890 ...                             # 用那个能通的
```

### 然后先验证，再往 USB 里灌 500 MB

```bash
python scripts/apk审计.py 输入法.apk
```

它会做四件事：查压缩包完整性（下载中断得到的是 `BadZipFile`，不是一个变短的文件）、
直接从二进制清单的字符串池里捞出权限集、扫 dex 里 20 多个遥测/广告 SDK 的特征包名、
列出代码里出现过的所有域名。一个「干净」的输入法应该扫不出统计分析厂商、也没有上报域名——
但这**不等于**「没有网络权限」。你验证了哪一层，就要说清楚是哪一层。

### 安装并启用

```bash
adb install -r -d 输入法.apk
adb shell ime enable  <包名>/<服务名>
adb shell ime set     <包名>/<服务名>
adb shell pm grant    <包名> android.permission.RECORD_AUDIO   # 只有带语音输入才需要
adb shell settings get secure default_input_method            # 必须回读出新的 id
```

`ime list -a -s` 会连未启用的服务一起列出；`ime list -s` 只列已启用的。确认要看后者。

## 第 3 步 —— 卸载旧输入法（到这一步才做）

```bash
adb shell su -c 'pm uninstall <旧包名>'
```

然后用四项检查证明它真的没了：

```bash
adb shell "pm list packages | grep -c <旧包名>"                                        # 0
adb shell "pm path <旧包名>"                                                          # 空
adb shell su -c 'ls -d /data/data/<旧包名> /data/app/*/<旧包名>* 2>/dev/null | wc -l'    # 0
adb shell settings get secure default_input_method                                    # 新输入法
```

### 顺手清掉当初为它搭的东西

为了压制旧输入法加的 hosts 黑名单或 iptables 规则，在它消失之后就变成了负债：
那些条目还会解析到 `127.0.0.1`，把同厂商的**别的**应用一起弄坏。这个项目里
`upl.baidu.com` 当初为了输入法被黑洞掉，留着会静默掐死百度网盘的上传。
所以要把厂商专属条目删掉、通用广告域名留着、重挂 hosts，并把开机脚本里对应逻辑一起摘掉：

```bash
adb shell su -c 'mount --bind /data/adb/modules/<模块>/system/etc/hosts /system/etc/hosts'
adb shell su -c 'iptables -S OUTPUT | grep uid-owner'   # 审计残留
```

残留的 `uid-owner ... REJECT` 规则特别危险，因为**UID 在卸载后会被系统回收**给下一个装的应用。
凡是绑在旧应用 UID 上的规则，一律删掉。

## 踩过的坑，每个都花过几小时

- **给云端输入法删掉 `INTERNET` 权限再重打包。** SDK 初始化时调 `socket(AF_INET)`，拿到 `EPERM`，
  进程直接 `System.exit(0)`，键盘第一次显示就闪退。输入法本身依赖网络才能工作时，
  要在域名层或防火墙层拦，不要去动权限。
- **相信 `pm disable-user` 的成功提示。** 必须查 `enabled=3`。
- **从 `/sdcard` 安装。** 很多版本上 SELinux 直接拒绝，要推到 `/data/local/tmp`。
- **忘了 `MSYS_NO_PATHCONV=1`。** 参数以 `/` 开头时，`/data/local/tmp/x` 会变成
  `C:/Program Files/Git/data/local/tmp/x`。
- **重打包时 `resources.arsc` 处于压缩状态。** Android 11 以上会拒绝安装；要把该条目改成
  `ZIP_STORED`，再 `zipalign` 并重新签名。
- **curl 退出码是 0 就当下载完成了。** 必须校验发布清单里的 SHA-256。

## 配套文件

- `references/cyime实测记录.md` —— 套流程在 CyIME 上跑通的完整数据，含实测下载速度、
  权限集、SDK 扫描结果、离线模型目录布局。
- `scripts/` —— `步骤1-禁用小米安全键盘.sh`、`步骤2-安装输入法.sh`、
  `步骤3-卸载旧输入法.sh`、`步骤4-核验状态.sh`，另有 `列出输入法.sh` 与 `apk审计.py`。
- `一键执行.sh` —— 四步串行，第一次失败就停。
