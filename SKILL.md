---
name: android-ime-switch
description: "Replace an Android input method safely on a rooted device: permanently disable Xiaomi/MIUI secure keyboard, install a new IME (CyIME or any APK) from GitHub/ModelScope, set it as default, then fully uninstall the old vendor IME without leaving the device keyboard-less. Use when asked to 换输入法 / 卸载输入法 / 装输入法 / 禁用小米安全键盘 / 去遥测输入法 / replace IME on MIUI, HyperOS, Redmi or POCO, or when verifying whether an input method APK ships telemetry or ad SDKs."
license: MIT
compatibility: "Requires adb with a rooted device (Magisk/KernelSU) for full uninstall and secure-keyboard disable. Windows + MSYS/git-bash is the primary shell; POSIX shells work with minor path changes. Python 3.9+ for the APK auditor."
metadata:
  version: "1.0"
  verified_device: "Redmi K70 (23013RK75C), MIUI/HyperOS, Magisk, adb over USB"
  verified_on: "2026-12-05"
---

# Android IME replacement

Three-phase job, and the **order matters**:

```
disable secure keyboard  ->  install new IME  ->  set default  ->  uninstall old IME  ->  verify
```

Never uninstall the old IME first. On MIUI, if the secure keyboard is still armed and no other IME is
enabled, the next text field forces the secure keyboard and you lose the ability to type anything —
including the password you may need to reinstall.

## Phase 0 — recon (always)

```bash
adb devices -l
adb shell settings get secure default_input_method
adb shell ime list -s                       # only ENABLED IMEs appear here
adb shell pm list packages | grep -iE 'input|ime'
adb shell su -c 'pm path <pkg>'             # /data/app = removable; /system = needs --user 0 or module
```

Record the current default. That string is your rollback.

Distinguish three "uninstalled" states before you believe anything:

| State | Command | Reality |
|---|---|---|
| user-level removal | `pm uninstall --user 0 <pkg>` | APK still in /system, package still listed |
| full removal | `su -c 'pm uninstall <pkg>'` | APK gone from /data/app, data gone |
| disabled | `pm disable-user <pkg>` | still installed, still listed |

A preinstalled IME that lives in `/data/app` (vendor bloat installed as an update, e.g.
`com.baidu.input_mi`) **can be fully removed** with root. One in `/system/app` cannot — disable it and
hide it instead.

## Phase 1 — permanently disable the MIUI secure keyboard

The package is `com.miui.securityinputmethod`. It is triggered by password fields
(`autofillHints: password`, `TextInputType.visiblePassword`) and it **bypasses the selected IME
entirely**, so it must be killed at package level, not per-app.

```bash
adb shell su -c 'pm disable --user 0 com.miui.securityinputmethod'
adb shell dumpsys package com.miui.securityinputmethod | grep -m1 enabled
```

Verify the state word, not the exit code:

| `enabled=` | Meaning |
|---|---|
| `0` | DEFAULT — still armed |
| `1` | ENABLED |
| `2` | DISABLED |
| `3` | DISABLED_USER — what you want |
| `4` | DISABLED_UNTIL_USED — will re-arm on first use |

`pm disable-user` frequently prints `new state: default` and silently does nothing. Use `pm disable`,
then confirm `enabled=3` in `dumpsys`.

## Phase 2 — install the new IME

### Pick a download source first

GitHub release assets are the slow path from CN networks. ModelScope mirrors the same bytes and is
usually 10–30× faster. Read the release manifest to get exact names, sizes and digests:

```bash
curl -s "https://www.modelscope.cn/api/v1/models/<org>/<repo>/repo?Revision=master&FilePath=app/releases.json"
# then download
curl -L -o ime.apk "https://www.modelscope.cn/models/<org>/<repo>/resolve/master/app/<ver>/<asset>.apk"
```

If the host has a local proxy (Clash on 7890/7897 is typical), bypass or use it explicitly — direct
GitHub over a dead route returns `code=000`, and a stale `HTTPS_PROXY` pointing at a closed port makes
`gh` fail with `unexpected EOF` instead of a network error:

```bash
curl --noproxy '*' ...                                        # skip a misconfigured proxy
curl -x http://127.0.0.1:7890 ...                             # use the working one
```

### Then verify before pushing 500 MB over USB

```bash
python scripts/apk-audit.py ime.apk
```

It checks zip integrity (an interrupted download yields `BadZipFile`, not a short file), dumps the
permission set straight from the binary manifest string pool, scans the dex for 20+ telemetry/ad SDK
signatures, and lists every hostname referenced in code. A "clean" IME should show no analytics
vendor and no reporting host — but that is **not** the same as "no network permission". Say which one
you verified.

### Install and enable

```bash
adb install -r -d ime.apk
adb shell ime enable  <pkg>/<service>
adb shell ime set     <pkg>/<service>
adb shell pm grant    <pkg> android.permission.RECORD_AUDIO   # only if it ships voice input
adb shell settings get secure default_input_method            # must echo the new id
```

`ime list -a -s` shows services even when not enabled; `ime list -s` shows only enabled ones. Use the
latter to confirm.

## Phase 3 — uninstall the old IME (only now)

```bash
adb shell su -c 'pm uninstall <old.pkg>'
```

Then prove it, all four checks:

```bash
adb shell "pm list packages | grep -c <old.pkg>"                       # 0
adb shell "pm path <old.pkg>"                                          # empty
adb shell su -c 'ls -d /data/data/<old.pkg> /data/app/*/<old.pkg>* 2>/dev/null | wc -l'   # 0
adb shell settings get secure default_input_method                     # new IME
```

### Clean up what you built for the old IME

Any hosts blacklist or iptables rule added to neuter the old IME becomes a liability once it is gone —
those entries keep resolving to `127.0.0.1` and break *other* apps from the same vendor. In this
project `upl.baidu.com` was blackholed for the IME and would have silently killed Baidu Netdisk
uploads. Remove vendor-specific entries, keep generic ad domains, remount, and strip the matching
logic from the boot script:

```bash
adb shell su -c 'mount --bind /data/adb/modules/<mod>/system/etc/hosts /system/etc/hosts'
adb shell su -c 'iptables -S OUTPUT | grep uid-owner'   # audit leftovers
```

Leftover `uid-owner ... REJECT` rules are dangerous because **UIDs get recycled** after uninstall.
Delete any rule keyed to the old app's UID.

## Anti-patterns that cost hours

- **Removing `INTERNET` from a cloud IME and repacking it.** The SDK calls `socket(AF_INET)` during
  init, gets `EPERM`, and the process calls `System.exit(0)`. The keyboard dies on first show. If the
  IME needs the network to function, block it at the domain or firewall layer instead.
- **Trusting `pm disable-user`'s success message.** Check `enabled=3`.
- **Installing from `/sdcard`.** SELinux denies it on many builds; push to `/data/local/tmp`.
- **Forgetting `MSYS_NO_PATHCONV=1`** on MSYS when an argument starts with `/` — `/data/local/tmp/x`
  becomes `C:/Program Files/Git/data/local/tmp/x`.
- **Repacking with a compressed `resources.arsc`.** Android 11+ refuses to install; rewrite the entry
  with `ZIP_STORED`, then `zipalign` and re-sign.
- **Calling a download "done" because curl exited 0.** Validate the SHA-256 from the release manifest.

## Reference

- `references/cyime.md` — the concrete CyIME deployment used to validate this skill, including
  measured download speeds, permission set, SDK scan results and model layout.
- `scripts/` — `01-disable-secure-keyboard.sh`, `02-install-ime.sh`, `03-uninstall-ime.sh`,
  `04-verify.sh`, plus `list-imes.sh` and `apk-audit.py`.
- `run-all.sh` — the four steps in order, aborting on first failure.
