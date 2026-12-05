#!/usr/bin/env python3
"""输入法 APK 静态体检。

装一个 500 MB 的包之前，先把三个问题回答掉：
  1. 这个文件是完整的 APK，还是下载断掉的残包？
  2. 它到底声明了哪些权限？
  3. 它有没有带遥测 / 广告 SDK，代码里会连哪些域名？

用法：
    python apk审计.py 输入法.apk [--sha256 期望值] [--json]
"""
import argparse
import hashlib
import json
import re
import sys
import zipfile

# 常见遥测、崩溃上报、广告 SDK 的包名片段。
SDK特征 = {
    "友盟": "com/umeng",
    "Bugly": "com/tencent/bugly",
    "Firebase": "com/google/firebase",
    "谷歌广告": "com/google/android/gms/ads",
    "Facebook 事件": "com/facebook/appevents",
    "AppsFlyer": "com/appsflyer",
    "神策": "com/sensorsdata",
    "GrowingIO": "com/growingio",
    "个推": "com/igexin",
    "极光推送": "cn/jpush",
    "TalkingData": "com/talkingdata",
    "AppLovin": "com/applovin",
    "Unity 广告": "com/unity3d/ads",
    "广点通": "com/qq/e/comm",
    "百度联盟": "com/baidu/mobads",
    "穿山甲": "com/bytedance/sdk",
    "Adjust": "com/adjust/sdk",
    "Sentry": "io/sentry",
    "Amplitude": "com/amplitude",
    "Mixpanel": "com/mixpanel",
    "Crashlytics": "com/google/firebase/crashlytics",
}

# 值得单独点名的权限，其余对输入法而言默认视为正常。
关注权限 = [
    "INTERNET", "ACCESS_NETWORK_STATE", "RECORD_AUDIO", "READ_CONTACTS",
    "READ_SMS", "READ_PHONE_STATE", "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION",
    "SYSTEM_ALERT_WINDOW", "READ_CALL_LOG", "GET_ACCOUNTS", "QUERY_ALL_PACKAGES",
]

遥测域名特征 = r"(analytics|umeng|bugly|sensorsdata|growing|talkingdata|appsflyer|adjust\.com|mixpanel|amplitude)"


def 体检(path):
    out = {"file": path, "ok": True, "errors": []}
    try:
        zf = zipfile.ZipFile(path)
        bad = zf.testzip()
        if bad is not None:
            out["ok"] = False
            out["errors"].append(f"条目损坏：{bad}")
    except zipfile.BadZipFile:
        out["ok"] = False
        out["errors"].append("BadZipFile —— 下载不完整，或者根本不是 APK")
        return out

    names = zf.namelist()
    out["entries"] = len(names)
    out["size_mb"] = round(sum(i.file_size for i in zf.infolist()) / 1048576, 1)

    with open(path, "rb") as fh:
        out["sha256"] = hashlib.sha256(fh.read()).hexdigest()

    # 二进制 XML 把字符串以 UTF-16LE 存在字符串池里，直接搜原始字节，
    # 免得为了读权限引入一个 AXML 解析器。
    manifest = zf.read("AndroidManifest.xml")
    perms = []
    for p in 关注权限:
        if ("android.permission." + p).encode("utf-16-le") in manifest:
            perms.append(p)
    out["permissions_watched"] = perms
    out["has_internet"] = "INTERNET" in perms

    dex_names = [n for n in names if n.endswith(".dex")]
    blob = b"".join(zf.read(n) for n in dex_names)
    out["dex_files"] = dex_names
    out["dex_mb"] = round(len(blob) / 1048576, 1)

    out["sdk_hits"] = [k for k, v in SDK特征.items() if v.encode() in blob]

    hosts = set()
    for raw in re.findall(rb"https?://([a-zA-Z0-9._-]{4,60})", blob):
        s = raw.decode("ascii", "ignore")
        parts = s.split(".")
        if len(parts) >= 2:
            hosts.add(".".join(parts[-2:]))
    out["host_domains"] = sorted(hosts)
    out["telemetry_domains"] = sorted(d for d in hosts if re.search(遥测域名特征, d))
    return out


def main():
    ap = argparse.ArgumentParser(description="输入法 APK 静态体检：完整性 / 权限 / 遥测 SDK / 域名")
    ap.add_argument("apk", help="待检查的 APK 文件")
    ap.add_argument("--sha256", help="发布清单里的期望摘要")
    ap.add_argument("--json", action="store_true", help="以 JSON 输出")
    a = ap.parse_args()

    r = 体检(a.apk)
    if a.sha256:
        r["sha256_expected"] = a.sha256
        r["sha256_match"] = r.get("sha256") == a.sha256
        if not r["sha256_match"]:
            r["ok"] = False
            r["errors"].append("摘要不一致")

    if a.json:
        print(json.dumps(r, ensure_ascii=False, indent=2))
    else:
        print(f"文件        {r['file']}")
        print(f"压缩包      {'完整性通过' if r['ok'] else '完整性失败'}  条目={r.get('entries')}  解压后={r.get('size_mb')} MB")
        if r.get("errors"):
            print(f"问题        {'；'.join(r['errors'])}")
        print(f"sha256      {r.get('sha256')}")
        print(f"dex         {r.get('dex_mb')} MB，共 {len(r.get('dex_files', []))} 个")
        print(f"关注的权限  {', '.join(r.get('permissions_watched') or ['（未命中关注清单）'])}")
        print(f"联网权限    {'有' if r.get('has_internet') else '无'}")
        print(f"命中插件    {', '.join(r.get('sdk_hits') or ['无'])}")
        print(f"遥测域名    {', '.join(r.get('telemetry_domains') or ['无'])}")
        print(f"全部域名    {', '.join(r.get('host_domains') or [])}")

    return 0 if r["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
