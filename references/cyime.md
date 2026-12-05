# CyIME — the deployment this skill was validated against

Device: Redmi K70 (23013RK75C), MIUI/HyperOS, Magisk root, adb over USB.

## Why this one

Rime-based, GPL-3.0, 2.6k stars, actively released. Its differentiator is that **all** sensing runs
on-device: SenseVoice/Paraformer speech recognition (via sherpa-onnx), handwriting, OCR, speaker
diarisation and live captions for deaf users. An `assembleOffline` Gradle variant drops the
`INTERNET` permission entirely, which makes network access impossible at the OS level rather than
merely unused.

## Download sources (measured 2026-12-05, CN network with local proxy on 7890)

| Source | Speed | Notes |
|---|---|---|
| ModelScope `resolve/master/app/<ver>/...` | ~4.6 MB/s | 520 MB full build in 48 s |
| `ghfast.top` | ~0.35 MB/s | 24 min for the same file |
| GitHub direct | fails (`code=000`) | route blocked without proxy |

ModelScope lags GitHub by a release or two on the directory listing API, but
`app/releases.json` carries the newest tag and its resolve URLs work as soon as the file is mirrored.

```bash
curl -s "https://www.modelscope.cn/api/v1/models/Cyletix/cyime-model/repo?Revision=master&FilePath=app/releases.json"
curl -L -o CyIME.apk "https://www.modelscope.cn/models/Cyletix/cyime-model/resolve/master/app/1.15.110/CyIME-1.15.110-full-arm64-v8a.apk"
```

Release manifest digest for 1.15.110 full-arm64:
`b6f2f6284fbc24a029957b73ea4760c54b01faa4cdb3ac8f1a0760503c8e67b5`

## Package identity

- package: `com.cyletix.cyime` (legacy identity `com.kingzcheung.xime` — the service class still uses
  the old namespace: `com.kingzcheung.xime.service.XimeInputMethodService`)
- launcher: `com.kingzcheung.xime.launcher.IconOriginal`
- settings: `com.kingzcheung.xime.MainActivity`
- arm64-v8a only; Android 9+.

## Audit result for 1.15.89 / 1.15.110 full

- Permissions declared: `INTERNET`, `ACCESS_NETWORK_STATE`, `RECORD_AUDIO`, `READ_CONTACTS`.
- Zero hits across 21 telemetry/ad SDK signatures (Umeng, Bugly, Firebase, Crashlytics, Sensors,
  GrowingIO, TalkingData, GDT, Pangle, AppLovin, UnityAds, AppsFlyer, Adjust, Sentry, Amplitude,
  Mixpanel, Getui, JPush, Baidu Mobads, Facebook Events, GMS Ads).
- 33 hostnames in dex: model mirrors (`huggingface.co`, `hf-mirror.com`, `modelscope.cn`,
  `aliyuncs.com`), BYOK endpoints (`openai.com`, `groq.com`, `siliconflow.cn`, `tencentmaas.com`),
  documentation links. No analytics domain.
- Single `classes.dex`, 13.7 MB.

**Precise claim:** no telemetry code, no ads — not "no network capability". The stock release keeps
`INTERNET` for model downloads, the extension store, update checks, online-ASR plugins and WebDAV
sync. For a physically air-gapped build, compile `assembleOffline`, which strips the permission.

## Model layout after first launch

`/data/data/com.cyletix.cyime/files/models` — 667 MB for the full build:

```
sensevoice-multilingual-int8    whole-sentence ASR, auto punctuation
paraformer-zh-en-int8           streaming zh/en
speaker-campplus-zh             diarisation for captions
xasr-zh-en-punct-int8           alternative zh-en
t9-ngram-small                  9-key phrase model
ochwpro                         handwriting
translate-zh-en / translate-en-zh
```

The full APK preloads these, so voice works with the radio off. The lite APK (~75 MB) downloads them
on demand from inside the app.

## Old IME cleanup that is easy to forget

The Baidu MIUI IME (`com.baidu.input_mi`, version 10.6.120.480, installed in `/data/app`, fully
removable) had been neutered with a hosts blacklist. After removal those entries kept breaking
unrelated Baidu apps — `upl.baidu.com` alone would have silently killed Netdisk uploads. Removed
entries: `loc.map.baidu.com`, `hmma.baidu.com`, `upl.baidu.com`, `stat.ime.baidu.jp`,
`statis.facemojikeyboard.com`, `globalmsg.facemojikeyboard.com`, `ufosdk.baidu.com`,
`ours.baidu.com`. Generic ad domains were left in place.

The boot script that keyed iptables rules to the IME's UID was rewritten to only handle
`com.miui.greenguard` and remount hosts — leaving a recycled UID in a REJECT rule would silently
cut off whatever app inherits that UID next.
