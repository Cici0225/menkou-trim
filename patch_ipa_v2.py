#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
v2 构建脚本：不再改写主二进制（避免 LIEF 重建 LINKEDIT / 破坏原始结构），
复用原包已有的 @executable_path/Myiosbp.dylib 加载位（原为一个第三方弹窗库），
把我们的 MenkouTweak dylib 直接放到该路径，主二进制与 Frameworks 保持原样。
"""
import argparse, base64, hashlib, io, json, os, shutil, subprocess, sys, zipfile, struct

from PIL import Image, ImageDraw

MODULE_PATH = "src/ModuleMyRevision/pages/index/index.js"
NEW_MODULE_JS = r'''__d(function(g,r,i,a,m,e,d){var _i=r(d[0]),React=_i(r(d[1])).default,RN=r(d[2]),native=r(d[3]),useState=React.useState,View=RN.View,Text=RN.Text,TouchableOpacity=RN.TouchableOpacity,StyleSheet=RN.StyleSheet,StatusBar=RN.StatusBar,SafeAreaView=RN.SafeAreaView;function LoginPage(){var s=useState(!1),loading=s[0],setLoading=s[1],onPress=function(){if(!loading){setLoading(!0);try{native&&"function"==typeof native.redirectLoginPage?native.redirectLoginPage(!1):native&&native.default&&"function"==typeof native.default.redirectLoginPage&&native.default.redirectLoginPage(!1)}catch(t){}setTimeout(function(){setLoading(!1)},1500)}};return React.createElement(SafeAreaView,{style:styles.root},React.createElement(StatusBar,{barStyle:"dark-content"}),React.createElement(View,{style:styles.hero},React.createElement(View,{style:styles.badge},React.createElement(Text,{style:styles.badgeText},"萤石")),React.createElement(Text,{style:styles.title},"我的"),React.createElement(Text,{style:styles.subtitle},"登录后即可同步设备与个人设置")),React.createElement(TouchableOpacity,{style:[styles.btn,loading&&styles.btnBusy],activeOpacity:.85,onPress:onPress,disabled:loading,accessibilityRole:"button"},React.createElement(Text,{style:styles.btnText},loading?"正在打开登录…":"登录")),React.createElement(Text,{style:styles.tip},"已精简为仅保留登录功能"))}var styles=StyleSheet.create({root:{flex:1,backgroundColor:"#F5F7FA",paddingHorizontal:24},hero:{alignItems:"center",paddingTop:96,paddingBottom:48},badge:{width:64,height:64,borderRadius:20,backgroundColor:"#1677FF",alignItems:"center",justifyContent:"center",marginBottom:20},badgeText:{color:"#FFFFFF",fontSize:16,fontWeight:"700"},title:{fontSize:30,fontWeight:"700",color:"#111827"},subtitle:{marginTop:10,fontSize:14,color:"#6B7280",textAlign:"center",lineHeight:20},btn:{height:52,borderRadius:14,backgroundColor:"#1677FF",alignItems:"center",justifyContent:"center"},btnBusy:{opacity:.6},btnText:{color:"#FFFFFF",fontSize:17,fontWeight:"600"},tip:{marginTop:18,fontSize:12,color:"#9CA3AF",textAlign:"center"}});Object.defineProperty(e,"__esModule",{value:!0}),e.default=LoginPage},"src/ModuleMyRevision/pages/index/index.js",["node_modules/@babel/runtime/helpers/interopRequireDefault.js","node_modules/react/index.js","node_modules/react-native/Libraries/react-native/react-native-implementation.js","src/ModuleMyRevision/utils/nativeFunction.js"]);'''

ROOT_MODULE_PATH = "src/ModuleMyRevision/index.js"
NEW_ROOT_JS = r"""__d(function(g,r,i,a,m,e,d){var _i=r(d[0]),React=_i(r(d[1])).default,Login=r(d[2]).default;function Root(){return React.createElement(Login)}Object.defineProperty(e,"__esModule",{value:!0}),e.default=Root},"src/ModuleMyRevision/index.js",["node_modules/@babel/runtime/helpers/interopRequireDefault.js","node_modules/react/index.js","src/ModuleMyRevision/pages/index/index.js"]);"""

def md5_bytes(b: bytes) -> str:
    return hashlib.md5(b).hexdigest()

def sha256_file(p: str) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def replace_module(s: str, module_path: str, new_module_js: str) -> str:
    key = '"%s"' % module_path
    idx = s.rfind(key)
    if idx < 0:
        raise RuntimeError("module not found in bundle: " + module_path)
    start = s.rfind("\n__d(function", 0, idx)
    if start >= 0:
        start += 1
    elif s.startswith("__d(function", 0):
        start = 0
    if start < 0 or (idx - start) > 300000:
        raise RuntimeError("cannot locate module start: " + module_path)
    dep_start = s.find("[", idx)
    dep_end = s.find(");", dep_start)
    if dep_end < 0:
        raise RuntimeError("cannot locate module end: " + module_path)
    end = dep_end + 2
    out = "".join(("\\u%04x" % ord(ch)) if ord(ch) > 127 else ch for ch in new_module_js)
    return s[:start] + out + s[end:]

def patch_js(app_dir: str):
    bundle_dir = os.path.join(app_dir, "YSRNResources.bundle", "ModuleMyRevision")
    js_path = os.path.join(bundle_dir, "biz.modulemyrevision.ios.js")
    s = open(js_path, "r", encoding="utf-8").read()
    s2 = replace_module(s, MODULE_PATH, NEW_MODULE_JS)
    s2 = replace_module(s2, ROOT_MODULE_PATH, NEW_ROOT_JS)
    open(js_path, "w", encoding="utf-8", newline="").write(s2)
    assets_dir = os.path.join(bundle_dir, "assets")
    if os.path.isdir(assets_dir):
        shutil.rmtree(assets_dir)
    fl_bytes = b"[]"
    open(os.path.join(bundle_dir, "fileList.json"), "wb").write(fl_bytes)
    meta_path = os.path.join(bundle_dir, "bundle.json")
    meta = json.load(open(meta_path, "r", encoding="utf-8"))
    meta["fileMD5"] = md5_bytes(s2.encode("utf-8"))
    meta["fileListMD5"] = md5_bytes(fl_bytes)
    with open(meta_path, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, separators=(",", ":"))
    print("[js] patched, md5=%s, fileList md5=%s" % (meta["fileMD5"], meta["fileListMD5"]))

def make_gear_png(size=48, color=(204, 204, 204, 255), bg=(0, 0, 0, 0)):
    import math
    S = size * 4
    im = Image.new("RGBA", (S, S), bg)
    dr = ImageDraw.Draw(im)
    cx = cy = S / 2
    teeth = 8
    outer_r = S * 0.40
    tooth_r = S * 0.33
    inner_r = S * 0.29
    pts = []
    for k in range(teeth * 4):
        ang = 2 * math.pi * k / (teeth * 4) - math.pi / 2
        r = outer_r if (k % 4) in (0, 1) else tooth_r
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    dr.polygon(pts, fill=color)
    r_disc = inner_r * 1.06
    dr.ellipse([cx - r_disc, cy - r_disc, cx + r_disc, cy + r_disc], fill=color)
    hole_r = S * 0.115
    dr.ellipse([cx - hole_r, cy - hole_r, cx + hole_r, cy + hole_r], fill=bg)
    return im.resize((size, size), Image.LANCZOS)

def make_gear_lottie(dark=False):
    im = make_gear_png(48, (204, 204, 204, 255) if not dark else (140, 146, 156, 255))
    buf = io.BytesIO()
    im.save(buf, format="PNG")
    data_uri = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode("ascii")
    return {
        "v": "5.7.13", "fr": 30, "ip": 0, "op": 50, "w": 24, "h": 24,
        "nm": "设置", "ddd": 0, "markers": [],
        "layers": [{
            "ddd": 0, "ind": 1, "ty": 0, "nm": "设置", "refId": "sequence_0", "sr": 1,
            "ks": {"o": {"a": 0, "k": 100, "ix": 11}, "r": {"a": 0, "k": 0, "ix": 10},
                   "p": {"a": 0, "k": [12, 12, 0], "ix": 2, "l": 2}, "a": {"a": 0, "k": [24, 24, 0], "ix": 1, "l": 2},
                   "s": {"a": 0, "k": [50, 50, 100], "ix": 6, "l": 2}},
            "ao": 0, "w": 48, "h": 48, "ip": 0, "op": 50, "st": 0, "bm": 0
        }],
        "assets": [
            {"id": "imgSeq_0", "w": 48, "h": 48, "u": "", "p": data_uri, "e": 1},
            {"id": "sequence_0", "layers": [{
                "ty": 2, "sc": "#00ffff", "refId": "imgSeq_0",
                "ks": {"p": {"a": 0, "k": [0, 0]}, "a": {"a": 0, "k": [0, 0]}, "s": {"a": 0, "k": [100, 100]},
                       "r": {"a": 0, "k": 0}, "o": {"a": 0, "k": 100}},
                "ip": 0, "st": 0, "op": 50, "sr": 1, "bm": 0
            }]}
        ]
    }

def patch_icons(app_dir: str, out_dir: str):
    bundle = os.path.join(app_dir, "YSTabbarModule.bundle")
    for name, dark in (("tabIcon4.json", False), ("tabIcon_dark4.json", True)):
        p = os.path.join(bundle, name)
        with open(p, "w", encoding="utf-8") as f:
            json.dump(make_gear_lottie(dark), f, separators=(",", ":"))
        print("[icon] replaced", name)
    make_gear_png(48).save(os.path.join(out_dir, "gear_preview.png"))

def replace_slot_dylib(app_dir: str, dylib_path: str):
    """用我们的 dylib 覆盖原包已加载的 Myiosbp.dylib（原为第三方弹窗库占位），主二进制零改动。"""
    dst = os.path.join(app_dir, "Myiosbp.dylib")
    if not os.path.exists(dst):
        raise RuntimeError("slot dylib Myiosbp.dylib not found in original app")
    shutil.copy2(dylib_path, dst)
    os.chmod(dst, 0o755)
    # 确认主二进制确实按该路径加载
    exe = os.path.join(app_dir, "VideoGo")
    with open(exe, "rb") as f:
        head = f.read(32768)
    magic, cpu, sub, ft, ncmds, sizeofcmds, flags, res = struct.unpack_from("<IiiIIIII", head, 0)
    assert magic == 0xfeedfacf
    off = 32
    found = False
    for _ in range(ncmds):
        cmd, cs = struct.unpack_from("<II", head, off)
        raw = head[off:off + cs]
        if cmd in (0xc, 0x18) and b"@executable_path/Myiosbp.dylib" in raw:
            found = True
        off += cs
    assert found, "main binary does not load @executable_path/Myiosbp.dylib"
    print("[dylib] replaced slot Myiosbp.dylib, size", os.path.getsize(dst))

def verify(workdir: str, orig_workdir: str, app_dir: str):
    orig_bin = os.path.join(orig_workdir, "Payload", "VideoGo.app", "VideoGo")
    new_bin = os.path.join(app_dir, "VideoGo")
    h1, h2 = sha256_file(orig_bin), sha256_file(new_bin)
    print("[verify] main binary sha256 equal original:", h1 == h2)
    assert h1 == h2, "main binary was modified!"
    assert not os.path.exists(os.path.join(app_dir, "Frameworks", "MenkouTweak.dylib")), "unexpected MenkouTweak.dylib in Frameworks"
    meta = json.load(open(os.path.join(app_dir, "YSRNResources.bundle", "ModuleMyRevision", "bundle.json")))
    js = open(os.path.join(app_dir, "YSRNResources.bundle", "ModuleMyRevision", "biz.modulemyrevision.ios.js"), "rb").read()
    fl = open(os.path.join(app_dir, "YSRNResources.bundle", "ModuleMyRevision", "fileList.json"), "rb").read()
    assert md5_bytes(js) == meta["fileMD5"] and md5_bytes(fl) == meta["fileListMD5"]
    print("[verify] JS/fileList md5 OK")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--orig-workdir", required=True, help="未修改的原始解包目录（含 Payload/），用于对比主二进制")
    ap.add_argument("--dylib", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--workdir", required=True)
    ap.add_argument("--outdir", default=".")
    args = ap.parse_args()
    if os.path.exists(args.workdir):
        shutil.rmtree(args.workdir)
    os.makedirs(args.workdir)
    with zipfile.ZipFile(args.src) as z:
        z.extractall(args.workdir)
    app_dir = os.path.join(args.workdir, "Payload", "VideoGo.app")
    if not os.path.isdir(app_dir):
        raise RuntimeError("VideoGo.app not found")
    patch_js(app_dir)
    patch_icons(app_dir, args.outdir)
    replace_slot_dylib(app_dir, args.dylib)
    verify(args.workdir, args.orig_workdir, app_dir)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    if os.path.exists(args.out):
        os.remove(args.out)
    subprocess.check_call(["zip", "-qry", "-9", os.path.abspath(args.out), "Payload"], cwd=args.workdir)
    print("[done]", args.out, os.path.getsize(args.out), "bytes", "md5=" + md5_bytes(open(args.out, "rb").read()))

if __name__ == "__main__":
    main()
