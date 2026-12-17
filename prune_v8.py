#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v8: remove mall / value-added / marketing RN bundles and unused tab icons; keep archive layout intact."""
import argparse, os, shutil, subprocess, zipfile

APP = "Payload/VideoGo.app/"
RN = APP + "YSRNResources.bundle/"
BUNDLES = [
    "EzMallIndex", "EzMallDetails", "EzMallSearch", "EzMallShoppingCart",
    "EzMallOrderSettlement", "EzMallComCategory", "EzMallSmartPlay",
    "EzMallMyBusinessCity", "EzMallPaymentResult", "EzMallTreferralTraffic",
    "DsEzMallUserBindingService",
    "ModuleVasAd", "ServiceAdvert", "ServiceValueAdded", "ModuleVasCard",
    "ServicePreviewBanner", "ServicePreviewBar", "ServicePreviewOperation",
    "ServiceCoupons", "ServiceUserLabel",
]
TAB_ICONS = [
    APP + "YSTabbarModule.bundle/tabIcon%d.json" % i for i in (1, 2, 3)
] + [
    APP + "YSTabbarModule.bundle/tabIcon_dark%d.json" % i for i in (1, 2, 3)
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="inp", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    if os.path.exists(args.out):
        os.remove(args.out)
    with zipfile.ZipFile(args.inp) as zin:
        names = zin.namelist()
        prefixes = [RN + b + "/" for b in BUNDLES]
        delete = [n for n in names if any(n.startswith(p) for p in prefixes) or n in TAB_ICONS]
        deleted_bytes = sum(zin.getinfo(n).file_size for n in delete if not zin.getinfo(n).is_dir())
        present_bundles = [b for b in BUNDLES if any(n.startswith(RN + b + "/") for n in names)]
        missing_bundles = [b for b in BUNDLES if b not in present_bundles]
        print("[v8] bundles matched: %d/%d, missing: %s" % (len(present_bundles), len(BUNDLES), ",".join(missing_bundles) or "none"))
        print("[v8] deleting %d entries, %d bytes uncompressed" % (len(delete), deleted_bytes))
    shutil.copy2(args.inp, args.out)
    if delete:
        print("[v8] delete args bytes ~%d" % sum(len(x) + 1 for x in delete))
        subprocess.check_call(["zip", "-q", "-d", os.path.abspath(args.out)] + delete)
    with zipfile.ZipFile(args.out) as zchk:
        remaining = [n for n in zchk.namelist() if any(n.startswith(p) for p in prefixes) or n in TAB_ICONS]
        assert not remaining, "still present: %s" % remaining[:5]
    print("[v8] wrote %s (%d bytes)" % (args.out, os.path.getsize(args.out)))


if __name__ == "__main__":
    main()
