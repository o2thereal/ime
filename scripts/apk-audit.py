#!/usr/bin/env python3
"""Static audit for an Android input-method APK.

Answers three questions before you install 500 MB:
  1. Is the file a complete APK, or a truncated download?
  2. What permissions does it actually declare?
  3. Does it carry telemetry / ad SDKs, and which hostnames does it talk to?

Usage:
    python apk-audit.py ime.apk [--sha256 EXPECTED] [--json]
"""
import argparse
import hashlib
import json
import re
import sys
import zipfile

# Package-name fragments of common telemetry, crash-reporting and ad SDKs.
SDK_SIGNATURES = {
    "Umeng": "com/umeng",
    "Bugly": "com/tencent/bugly",
    "Firebase": "com/google/firebase",
    "GMS Ads": "com/google/android/gms/ads",
    "Facebook Events": "com/facebook/appevents",
    "AppsFlyer": "com/appsflyer",
    "SensorsData": "com/sensorsdata",
    "GrowingIO": "com/growingio",
    "Getui": "com/igexin",
    "JPush": "cn/jpush",
    "TalkingData": "com/talkingdata",
    "AppLovin": "com/applovin",
    "UnityAds": "com/unity3d/ads",
    "GDT": "com/qq/e/comm",
    "Baidu Mobads": "com/baidu/mobads",
    "Pangle": "com/bytedance/sdk",
    "Adjust": "com/adjust/sdk",
    "Sentry": "io/sentry",
    "Amplitude": "com/amplitude",
    "Mixpanel": "com/mixpanel",
    "Crashlytics": "com/google/firebase/crashlytics",
}

# Permissions worth flagging: everything else is assumed benign for an IME.
WATCHED_PERMS = [
    "INTERNET", "ACCESS_NETWORK_STATE", "RECORD_AUDIO", "READ_CONTACTS",
    "READ_SMS", "READ_PHONE_STATE", "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION",
    "SYSTEM_ALERT_WINDOW", "READ_CALL_LOG", "GET_ACCOUNTS", "QUERY_ALL_PACKAGES",
]


def audit(path):
    out = {"file": path, "ok": True, "errors": []}
    try:
        zf = zipfile.ZipFile(path)
        bad = zf.testzip()
        if bad is not None:
            out["ok"] = False
            out["errors"].append(f"corrupt entry: {bad}")
    except zipfile.BadZipFile:
        out["ok"] = False
        out["errors"].append("BadZipFile — truncated download or not an APK")
        return out

    names = zf.namelist()
    out["entries"] = len(names)
    out["size_mb"] = round(sum(i.file_size for i in zf.infolist()) / 1048576, 1)

    with open(path, "rb") as fh:
        out["sha256"] = hashlib.sha256(fh.read()).hexdigest()

    # Binary XML stores strings as UTF-16LE in the string pool; search raw bytes
    # rather than pulling in an AXML parser.
    manifest = zf.read("AndroidManifest.xml")
    perms = []
    for p in WATCHED_PERMS:
        if ("android.permission." + p).encode("utf-16-le") in manifest:
            perms.append(p)
    out["permissions_watched"] = perms
    out["has_internet"] = "INTERNET" in perms

    dex_names = [n for n in names if n.endswith(".dex")]
    blob = b"".join(zf.read(n) for n in dex_names)
    out["dex_files"] = dex_names
    out["dex_mb"] = round(len(blob) / 1048576, 1)

    out["sdk_hits"] = [k for k, v in SDK_SIGNATURES.items() if v.encode() in blob]

    hosts = set()
    for raw in re.findall(rb"https?://([a-zA-Z0-9._-]{4,60})", blob):
        s = raw.decode("ascii", "ignore")
        parts = s.split(".")
        if len(parts) >= 2:
            hosts.add(".".join(parts[-2:]))
    out["host_domains"] = sorted(hosts)
    out["telemetry_domains"] = sorted(
        d for d in hosts
        if re.search(r"(analytics|umeng|bugly|sensorsdata|growing|talkingdata|appsflyer|adjust\.com|mixpanel|amplitude)", d)
    )
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("apk")
    ap.add_argument("--sha256", help="expected digest from the release manifest")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    r = audit(a.apk)
    if a.sha256:
        r["sha256_expected"] = a.sha256
        r["sha256_match"] = r.get("sha256") == a.sha256
        if not r["sha256_match"]:
            r["ok"] = False
            r["errors"].append("sha256 mismatch")

    if a.json:
        print(json.dumps(r, ensure_ascii=False, indent=2))
    else:
        print(f"file          {r['file']}")
        print(f"archive       {'OK' if r['ok'] else 'FAIL'}  entries={r.get('entries')}  uncompressed={r.get('size_mb')} MB")
        if r.get("errors"):
            print(f"errors        {'; '.join(r['errors'])}")
        print(f"sha256        {r.get('sha256')}")
        print(f"dex           {r.get('dex_mb')} MB in {len(r.get('dex_files', []))} file(s)")
        print(f"permissions   {', '.join(r.get('permissions_watched') or ['(none watched)'])}")
        print(f"internet      {'YES' if r.get('has_internet') else 'NO'}")
        print(f"sdk hits      {', '.join(r.get('sdk_hits') or ['none'])}")
        print(f"telemetry     {', '.join(r.get('telemetry_domains') or ['none'])}")
        print(f"domains       {', '.join(r.get('host_domains') or [])}")

    return 0 if r["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
