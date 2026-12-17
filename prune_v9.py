#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v9: remove the four third-party ad SDK frameworks (replace with tiny stub frameworks)
and delete all ad resource bundles in the app root."""
import argparse, os, shutil, subprocess, sys, zipfile

APP = "Payload/VideoGo.app/"
FRAMEWORKS = ["KSAdSDK", "GDTMobSDK", "QuMengAdSDK", "JTAdSDK"]
ROOT_BUNDLES = [
    "baidumobadsdk.bundle", "CSJAdSDK.bundle", "Leadmoad.bundle",
    "LMKYAdSDK.bundle", "CXAdsBundle.bundle", "MSAdSDK.bundle",
    "QuMengAdBundle.bundle", "UbrAdSDK.bundle", "C_YSAdvSDK.bundle",
    "KSUVideoViewResource.bundle", "KSUVideoAdResource.bundle",
    "KSUUIResource.bundle", "KSUSplashAdResource.bundle",
    "KSUNativeAdResources.bundle", "KSUInterstitialAdResource.bundle",
    "KSUImagePlayerResource.bundle", "KSUFeedAdResource.bundle",
    "KSUDrawAdResource.bundle", "KSUConversionResource.bundle",
    "KSUBannerAdResource.bundle", "KSUAdDebugToolResource.bundle",
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="inp", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--stub-dir", required=True)
    args = ap.parse_args()
    if os.path.exists(args.out):
        os.remove(args.out)

    fw_prefixes = [APP + "Frameworks/" + f + ".framework/" for f in FRAMEWORKS]
    bundle_prefixes = [APP + b + "/" for b in ROOT_BUNDLES]
    prefixes = fw_prefixes + bundle_prefixes

    with zipfile.ZipFile(args.inp) as zin:
        names = zin.namelist()
        delete = [n for n in names if any(n.startswith(p) for p in prefixes)]
        deleted_bytes = sum(zin.getinfo(n).file_size for n in delete if not zin.getinfo(n).is_dir())
        present_fw = [f for f in FRAMEWORKS if any(n.startswith(APP + "Frameworks/" + f + ".framework/") for n in names)]
        present_bundles = [b for b in ROOT_BUNDLES if any(n.startswith(APP + b + "/") for n in names)]
        print("[v9] frameworks matched: %d/%d, root bundles matched: %d/%d" % (len(present_fw), len(FRAMEWORKS), len(present_bundles), len(ROOT_BUNDLES)))
        print("[v9] deleting %d entries, %d bytes uncompressed" % (len(delete), deleted_bytes))
        assert len(present_fw) == len(FRAMEWORKS), "missing frameworks: %s" % (set(FRAMEWORKS) - set(present_fw))

    shutil.copy2(args.inp, args.out)
    if delete:
        print("[v9] delete args bytes ~%d" % sum(len(x) + 1 for x in delete))
        subprocess.check_call(["zip", "-q", "-d", os.path.abspath(args.out)] + delete)

    # Re-add tiny stub frameworks (arm64 dylib + original Info.plist + ad-hoc CodeSignature)
    added = []
    with zipfile.ZipFile(args.out, "a", zipfile.ZIP_DEFLATED) as zout:
        for fw in FRAMEWORKS:
            src_dir = os.path.join(args.stub_dir, fw + ".framework")
            if not os.path.isfile(os.path.join(src_dir, fw)):
                raise RuntimeError("stub binary missing: %s" % os.path.join(src_dir, fw))
            for root, _, files in os.walk(src_dir):
                for fn in sorted(files):
                    full = os.path.join(root, fn)
                    rel = os.path.relpath(full, src_dir)
                    arc = APP + "Frameworks/" + fw + ".framework/" + rel.replace(os.sep, "/")
                    zi = zipfile.ZipInfo(arc, date_time=(2026, 12, 17, 0, 0, 0))
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    zi.external_attr = (0o100755 if fn == fw else 0o100644) << 16
                    with open(full, "rb") as fh:
                        zout.writestr(zi, fh.read())
                    added.append((arc, os.path.getsize(full)))
    print("[v9] added %d stub entries, %d bytes uncompressed" % (len(added), sum(s for _, s in added)))

    with zipfile.ZipFile(args.out) as zchk:
        names = set(zchk.namelist())
        left_old = [n for n in names if any(n.startswith(p) for p in bundle_prefixes)]
        assert not left_old, "root bundle leftovers: %s" % left_old[:5]
        for fw in FRAMEWORKS:
            p = APP + "Frameworks/" + fw + ".framework/" + fw
            assert p in names, "stub missing: " + p
            extra = [n for n in names if n.startswith(APP + "Frameworks/" + fw + ".framework/") and n not in {a for a, _ in added}]
            assert not extra, "framework leftovers: %s" % extra[:5]
    print("[v9] wrote %s (%d bytes)" % (args.out, os.path.getsize(args.out)))


if __name__ == "__main__":
    main()
