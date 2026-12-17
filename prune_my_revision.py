#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v7: physically drop Metro modules in ModuleMyRevision that are unreachable from the new entry."""
import argparse, hashlib, json, os, re, shutil, subprocess, tempfile, zipfile

JS_REL = "Payload/VideoGo.app/YSRNResources.bundle/ModuleMyRevision/biz.modulemyrevision.ios.js"
META_REL = "Payload/VideoGo.app/YSRNResources.bundle/ModuleMyRevision/bundle.json"
ENTRY = "src/ModuleMyRevision/index.js"


def prune_bundle(s: str) -> str:
    lines = s.split("\n")
    mods = {}
    for i, line in enumerate(lines):
        m = re.search(r',"([^"]+)",(\[[^\]]*\]\));$', line)
        if not m:
            raise RuntimeError("unexpected Metro bundle line %d" % i)
        mods[m.group(1)] = (i, json.loads(m.group(2)[:-1]))
    seen, stack = set(), [ENTRY]
    while stack:
        mid = stack.pop()
        if mid in seen or mid not in mods:
            continue
        seen.add(mid)
        for dep in mods[mid][1]:
            if dep in mods:
                stack.append(dep)
    keep = {mods[mid][0] for mid in seen}
    out = [line for i, line in enumerate(lines) if i in keep]
    removed = len(lines) - len(out)
    removed_bytes = sum(len(l) for i, l in enumerate(lines) if i not in keep)
    print("[v7] modules %d -> %d, removed %d (%d bytes)" % (len(lines), len(out), removed, removed_bytes))
    assert ENTRY in seen and len(out) == len(seen)
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="inp", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    if os.path.exists(args.out):
        os.remove(args.out)
    with zipfile.ZipFile(args.inp) as zin:
        js_raw = zin.read(JS_REL)
        meta = json.loads(zin.read(META_REL).decode("utf-8"))
        js_new = prune_bundle(js_raw.decode("utf-8")).encode("utf-8")
        meta["fileMD5"] = hashlib.md5(js_new).hexdigest()
        meta_new = json.dumps(meta, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        print("[v7] old js %d bytes -> new js %d bytes, md5=%s" % (len(js_raw), len(js_new), meta["fileMD5"]))
    shutil.copy2(args.inp, args.out)
    tmp = tempfile.mkdtemp(prefix="v7prune_")
    try:
        for rel, data in ((JS_REL, js_new), (META_REL, meta_new)):
            dst = os.path.join(tmp, rel)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with open(dst, "wb") as f:
                f.write(data)
        subprocess.check_call(["zip", "-q", "-9", os.path.abspath(args.out), JS_REL, META_REL], cwd=tmp)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    with zipfile.ZipFile(args.out) as zchk:
        assert hashlib.md5(zchk.read(JS_REL)).hexdigest() == meta["fileMD5"]
        assert json.loads(zchk.read(META_REL).decode("utf-8"))["fileMD5"] == meta["fileMD5"]
    print("[v7] wrote %s (%d bytes)" % (args.out, os.path.getsize(args.out)))


if __name__ == "__main__":
    main()
