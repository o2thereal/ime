# 安卓输入法替换（ime）

在已 root 的 MIUI / HyperOS 设备上换掉系统输入法，并把小米安全键盘永久关掉。

## 装哪个输入法：CyIME

本仓库的流程是通用的，任何 APK 都能装；但实测跑通、并且推荐用的是这个开源项目：

- **项目源码（GitHub）**：<https://github.com/Cyletix/CyIME>
- **作者官网（功能说明 / 演示）**：<https://cyletix.github.io/CyIME/>
- **最新发行版**：<https://github.com/Cyletix/CyIME/releases/latest>
- **国内下载（ModelScope 镜像，比 GitHub 快 10–30 倍）**：<https://www.modelscope.cn/models/Cyletix/cyime-model>

选它的理由：GPL-3.0，代码可审计；没有统计 SDK、没有广告、没有上报域名；语音、手写、OCR 全在本机跑，
不联网也能用；源码里有 `assembleOffline` 构建，能编出连 `INTERNET` 权限都没有的版本。

下载完整版（自带离线语音模型，约 520 MB）：

```bash
curl -L -o CyIME.apk "https://www.modelscope.cn/models/Cyletix/cyime-model/resolve/master/app/1.15.110/CyIME-1.15.110-full-arm64-v8a.apk"
# 校验：b6f2f6284fbc24a029957b73ea4760c54b01faa4cdb3ac8f1a0760503c8e67b5
```

它只有 arm64-v8a、Android 9 以上。装之前先跑一遍 `scripts/apk审计.py`，体检细节见
[references/cyime实测记录.md](references/cyime实测记录.md)。

## 三件事分开做，顺序不能换

| 步骤 | 做什么 | 脚本 |
|---|---|---|
| 1 | 永久禁用小米安全键盘 | `scripts/步骤1-禁用小米安全键盘.sh` |
| 2 | 安装新输入法并设为默认 | `scripts/步骤2-安装输入法.sh` |
| 3 | 彻底卸载旧输入法 | `scripts/步骤3-卸载旧输入法.sh` |
| 4 | 端到端核验 | `scripts/步骤4-核验状态.sh` |

为什么是这个顺序：安全键盘由密码框直接唤起，**绕过**你当前选中的输入法，所以必须先关掉它；
新输入法先装好并设为默认，才有资格去卸旧的；否则设备会立刻陷入没有任何输入法的状态，
而小米的密码框又会把安全键盘叫回来，你就连重装要用的密码都输不进去。

## 快速开始

```bash
git clone https://github.com/o2thereal/ime.git
cd ime

# 一次跑完
./一键执行.sh 输入法.apk com.baidu.input_mi <设备序列号>

# 或者只跑某一步
./scripts/步骤1-禁用小米安全键盘.sh
./scripts/步骤2-安装输入法.sh 输入法.apk --不授权录音
./scripts/步骤3-卸载旧输入法.sh com.baidu.input_mi
./scripts/步骤4-核验状态.sh <设备序列号> com.baidu.input_mi
```

## 先看清单再动手

```bash
./scripts/列出输入法.sh              # 所有输入法、启用状态、安装位置、当前默认
python scripts/apk审计.py x.apk      # 完整性 / 权限 / 统计SDK / 域名
```

`apk审计.py` 回答的是「装一个 500 MB 的包之前必须先问的三个问题」：文件是不是下载残了、
它到底声明了什么权限、它有没有带统计和广告 SDK。注意区分两件事：**没有遥测代码**不等于
**没有网络权限**，报告会分开给。

## 判定依据，不看退出码

- 安全键盘：`dumpsys package com.miui.securityinputmethod` 里 `enabled=` 必须是 `2` 或 `3`。
  `pm disable-user` 经常打印成功但 `enabled=0`（仍武装），所以脚本会升级到 `pm disable` 再复查。
- 卸载：四项全过才算干净 —— 包列表计数 0、`pm path` 为空、`/data/data` 与 `/data/app` 目录数 0、
  默认输入法指向新输入法。
- 安装：`settings get secure default_input_method` 必须回读出新服务的完整 id。

## 卸载前有两道闸

`步骤3-卸载旧输入法.sh` 会拒绝执行两种情况：目标是当前默认输入法、目标是设备上唯一启用的输入法。
确实要裸奔再加 `--强制`。卸载后脚本会列出 `iptables` 里残留的 `uid-owner` 规则 ——
UID 会被系统回收，旧规则会静默切断下一个继承该 UID 的应用。

## 已知的坑

完整清单在 [SKILL.md](SKILL.md)，最贵的几个：

- 给云端输入法删 `INTERNET` 权限再重打包，SDK 初始化时 `socket(AF_INET)` 拿到 `EPERM`，
  进程 `System.exit(0)`，键盘一显示就闪退。要在域名或防火墙层拦，不要动权限。
- `MSYS_NO_PATHCONV=1`，否则 `/data/local/tmp/x` 会变成 `C:/Program Files/Git/data/local/tmp/x`。
- 从 `/sdcard` 安装会被 SELinux 拒绝，放 `/data/local/tmp`。
- `resources.arsc` 压缩会导致 Android 11 以上安装失败，需 `ZIP_STORED` 后 `zipalign` 再重签。
- 下载「成功」不等于文件完整，要校验发布清单里的 SHA-256。

## 实测记录

[references/cyime实测记录.md](references/cyime实测记录.md) 是这套流程在 Redmi K70 上跑通的完整数据：
下载源速度对比（ModelScope 4.6 MB/s，镜像 0.35 MB/s）、权限集、21 个统计/广告 SDK 的扫描结果、
离线模型目录布局，以及卸载旧输入法后必须清理的 hosts 条目。

## 目录结构

```
ime/
├── SKILL.md                      完整知识与判定依据
├── README.md                     本文件
├── 一键执行.sh                    四步串行，首个失败即停
├── scripts/
│   ├── 步骤1-禁用小米安全键盘.sh
│   ├── 步骤2-安装输入法.sh
│   ├── 步骤3-卸载旧输入法.sh
│   ├── 步骤4-核验状态.sh
│   ├── 列出输入法.sh
│   └── apk审计.py
└── references/
    └── cyime实测记录.md
```

## 许可

MIT
