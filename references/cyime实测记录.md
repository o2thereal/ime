# CyIME —— 这套流程的实测对象

- 源码：<https://github.com/Cyletix/CyIME>
- 官网：<https://cyletix.github.io/CyIME/>
- 最新发行版：<https://github.com/Cyletix/CyIME/releases/latest>
- 国内下载镜像：<https://www.modelscope.cn/models/Cyletix/cyime-model>

设备：Redmi K70（23013RK75C），MIUI/HyperOS，Magisk root，USB 连 adb。

## 为什么选它

基于 Rime，GPL-3.0，2.6k star，持续发版。它的差异化在于**所有**感知类功能都在本机跑：
SenseVoice / Paraformer 语音识别（走 sherpa-onnx）、手写、OCR、说话人分离，以及给听障用户的实时字幕。
它有一个 `assembleOffline` 构建变体，直接把 `INTERNET` 权限删掉，于是断网不是「没用到」，
而是系统层面根本不可能联网。

## 下载源实测（2026-12-05，国内网络，本机代理在 7890）

| 来源 | 速度 | 备注 |
|---|---|---|
| ModelScope `resolve/master/app/<版本>/...` | 约 4.6 MB/s | 520 MB 完整包 48 秒拉完 |
| `ghfast.top` 镜像 | 约 0.35 MB/s | 同一个文件要 24 分钟 |
| GitHub 直连 | 失败（`code=000`） | 不走代理路由被断 |

ModelScope 的目录列表接口比 GitHub 晚一两个版本，但 `app/releases.json` 里带的是最新 tag，
只要文件镜像过去了，resolve 链接立刻可用。

```bash
curl -s "https://www.modelscope.cn/api/v1/models/Cyletix/cyime-model?Revision=master&FilePath=app/releases.json"
curl -L -o CyIME.apk "https://www.modelscope.cn/models/Cyletix/cyime-model/resolve/master/app/1.15.110/CyIME-1.15.110-full-arm64-v8a.apk"
```

1.15.110 完整 arm64 包的发布摘要：
`b6f2f6284fbc24a029957b73ea4760c54b01faa4cdb3ac8f1a0760503c8e67b5`

## 包身份

- 包名：`com.cyletix.cyime`（历史身份是 `com.kingzcheung.xime` —— 服务类至今还在用旧命名空间：
  `com.kingzcheung.xime.service.XimeInputMethodService`）
- 启动入口：`com.kingzcheung.xime.launcher.IconOriginal`
- 设置页：`com.kingzcheung.xime.MainActivity`
- 只有 arm64-v8a，Android 9 以上。

## 1.15.89 / 1.15.110 完整版的体检结果

- 声明的权限：`INTERNET`、`ACCESS_NETWORK_STATE`、`RECORD_AUDIO`、`READ_CONTACTS`。
- 21 个遥测/广告 SDK 特征全部 0 命中（友盟、Bugly、Firebase、Crashlytics、神策、GrowingIO、
  TalkingData、广点通、穿山甲、AppLovin、Unity 广告、AppsFlyer、Adjust、Sentry、Amplitude、
  Mixpanel、个推、极光、百度联盟、Facebook 事件、谷歌广告）。
- dex 里 33 个域名：模型镜像（`huggingface.co`、`hf-mirror.com`、`modelscope.cn`、
  `aliyuncs.com`）、自带 key 才会用的接口（`openai.com`、`groq.com`、`siliconflow.cn`、
  `tencentmaas.com`），以及文档链接。没有任何统计分析域名。
- 只有一个 `classes.dex`，13.7 MB。

**准确的说法是**：没有遥测代码、没有广告 —— 但不等于「没有联网能力」。官方发布包保留
`INTERNET`，用于下载模型、扩展商店、检查更新、在线语音插件和 WebDAV 同步。
要做到物理级断网，编译 `assembleOffline`，那个变体会把权限整个删掉。

## 首次启动后的模型布局

`/data/data/com.cyletix.cyime/files/models` —— 完整版 667 MB：

```
sensevoice-multilingual-int8    整句识别，自动标点
paraformer-zh-en-int8           流式中英
speaker-campplus-zh             字幕用的说话人分离
xasr-zh-en-punct-int8           备用中英
t9-ngram-small                  九键词组模型
ochwpro                         手写
translate-zh-en / translate-en-zh
```

完整版把这些模型预置在包里，所以关掉射频也能用语音。轻量版（约 75 MB）是在应用内按需下载。

## 卸载旧输入法后容易忘的清理

百度小米版输入法（`com.baidu.input_mi`，版本 10.6.120.480，装在 `/data/app`，可以彻底删）
当初是靠一份 hosts 黑名单压制的。删掉之后那些条目还在继续坑同一家的其他应用 ——
光是 `upl.baidu.com` 就会静默掐死百度网盘的上传。已删除的条目：
`loc.map.baidu.com`、`hmma.baidu.com`、`upl.baidu.com`、`stat.ime.baidu.jp`、
`statis.facemojikeyboard.com`、`globalmsg.facemojikeyboard.com`、`ufosdk.baidu.com`、
`ours.baidu.com`。通用广告域名保留。

那个把 iptables 规则绑到输入法 UID 上的开机脚本也重写了，现在只处理 `com.miui.greenguard`
和重挂 hosts —— 把回收掉的 UID 留在一条 REJECT 规则里，会静默切断下一个继承该 UID 的应用。
