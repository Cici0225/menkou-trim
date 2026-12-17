#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Apply v13 fixes to the v12 Menkou source tree before building.

Text-only build step; idempotent.
"""
import base64
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def patch_tabbar():
    p = ROOT / "tweak" / "MenkouTabBar.m"
    s = p.read_text(encoding="utf-8")
    if "MenkouMessageHostViewController" in s:
        print("[apply_v13] MenkouTabBar.m already patched")
        return
    old = "//   1 消息 (YSMessageListViewController)\n"
    assert old in s
    s = s.replace(old, "//   1 消息 (same entry as home header message button)\n")

    old = '''    params[@"fromKey"] = @"MenkouSettingsTab";
    params[@"biz"] = @"ModuleMySetting";
    params[@"entry"] = @"setting";
'''
    assert old in s
    s = s.replace(old, '''    params[@"fromKey"] = @"MenkouSettingsTab";
''')

    old = '''static id MenkouCreateMessageViewController(void) {
    Class cls = objc_getClass("YSMessageListViewController");
    if (!cls) return nil;
    SEL initSel = sel_registerName("initWithShowMsgType:");
    if (!class_getInstanceMethod(cls, initSel)) return nil;
    id msg = ((id (*)(id, SEL, unsigned long))objc_msgSend)([cls alloc], initSel, 0UL);
    if (msg) {
        if (MenkouResponds(msg, "setTitle:")) {
            ((void (*)(id, SEL, id))objc_msgSend)(msg, sel_registerName("setTitle:"), @"消息");
        }
    }
    return msg; // caller owns
}
'''
    new = '''static BOOL gMessageOpenStarted = NO;
static BOOL gMessageFinalized = NO;

static void MenkouMessageHostDidAppear(id host);

@interface MenkouMessageHostViewController : UIViewController
@end

@implementation MenkouMessageHostViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"消息";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:spinner];
    [NSLayoutConstraint activateConstraints:@[
        [spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor]
    ]];
    [spinner startAnimating];
    [spinner release];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    MenkouMessageHostDidAppear(self);
}
@end

static id MenkouMessageServiceInstance(void) {
    Class mgrCls = objc_getClass("YSServiceManager");
    if (!mgrCls) return nil;
    id mgr = nil;
    if ([mgrCls respondsToSelector:sel_registerName("shared")]) {
        mgr = MenkouMsg0((id)mgrCls, "shared");
    }
    if (!mgr) return nil;
    if (!MenkouResponds(mgr, "serviceInstanceFromProtocol:")) return nil;
    Protocol *proto = NSProtocolFromString(@"YSMessageModuleProtocol");
    if (!proto) return nil;
    return ((id (*)(id, SEL, Protocol *))objc_msgSend)(mgr, sel_registerName("serviceInstanceFromProtocol:"), proto);
}

static id MenkouCreateFallbackNewMessageViewController(void) {
    Class cls = objc_getClass("YSNewMessageModuleService");
    if (!cls) return nil;
    id svc = [[cls alloc] init];
    id vc = nil;
    if (svc && MenkouResponds(svc, "YSNewMessageListViewController")) {
        vc = MenkouMsg0(svc, "YSNewMessageListViewController");
    }
    [svc release];
    return vc;
}

static void MenkouMessageFinalizeRoot(id host, UINavigationController *nav) {
    if (!nav || gMessageFinalized) return;
    UIViewController *top = nav.topViewController;
    if (!top || top == (UIViewController *)host) return;
    gMessageFinalized = YES;
    [top setHidesBottomBarWhenPushed:NO];
    top.navigationItem.hidesBackButton = YES;
    top.navigationItem.leftBarButtonItem = nil;
    top.navigationItem.leftBarButtonItems = nil;
    if (nav.viewControllers.count > 1) {
        [nav setViewControllers:@[top] animated:NO];
    }
}

static void MenkouMessagePollFinalize(id host, NSUInteger attempt) {
    if (!gTabBarController || gMessageFinalized) return;
    NSArray *vcs = [gTabBarController viewControllers];
    if (vcs.count <= 1) return;
    id navObj = [vcs objectAtIndex:1];
    if (![navObj isKindOfClass:[UINavigationController class]]) return;
    UINavigationController *nav = (UINavigationController *)navObj;
    UIViewController *top = nav.topViewController;
    if (top && top != (UIViewController *)host) {
        MenkouMessageFinalizeRoot(host, nav);
        return;
    }
    if (attempt >= 30) {
        id vc = MenkouCreateFallbackNewMessageViewController();
        if (vc) {
            [vc setHidesBottomBarWhenPushed:NO];
            [nav setViewControllers:@[vc] animated:NO];
            gMessageFinalized = YES;
        }
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MenkouMessagePollFinalize(host, attempt + 1);
    });
}

static void MenkouMessageHostDidAppear(id host) {
    if (gMessageOpenStarted || gMessageFinalized || !gTabBarController) return;
    if (![host isKindOfClass:[MenkouMessageHostViewController class]]) return;
    UIViewController *hostVC = (UIViewController *)host;
    if (!hostVC.view.window) return;
    NSArray *vcs = [gTabBarController viewControllers];
    if (vcs.count <= 1) return;
    id navObj = [vcs objectAtIndex:1];
    if (![navObj isKindOfClass:[UINavigationController class]]) return;
    UINavigationController *nav = (UINavigationController *)navObj;
    if (nav.topViewController != hostVC) return;
    gMessageOpenStarted = YES;

    id svc = MenkouMessageServiceInstance();
    if (svc && MenkouResponds(svc, "openFlutterMessageListPage")) {
        // Same entry as home header msgCentetButtonClick -> pushToFlutterMessageListPage
        // when logged in: picks Flutter or native using the gray switch.
        ((void (*)(id, SEL))objc_msgSend)(svc, sel_registerName("openFlutterMessageListPage"));
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MenkouMessagePollFinalize(host, 0);
    });
}

static id MenkouCreateMessageViewController(void) {
    return [[MenkouMessageHostViewController alloc] init]; // caller owns
}
'''
    assert old in s
    s = s.replace(old, new)

    repls = [
        ('''    if (!home || !settings) {
        if (settings) [settings release];
        return vc;
    }''',
         '''    if (!home || !settings) {
        return vc;
    }'''),
        ('''    if (!msg || !search) {
        if (msg) [msg release];
        if (search) [search release];
        [settings release];
        return vc;
    }''',
         '''    if (!msg || !search) {
        if (msg) [msg release];
        if (search) [search release];
        return vc;
    }'''),
        ('''    if (!settingsNav || !msgNav || !searchNav) {
        if (settingsNav) [settingsNav release];
        if (msgNav) [msgNav release];
        if (searchNav) [searchNav release];
        [settings release];
        [msg release];
        [search release];
        return vc;
    }
    [settings release];
    [msg release];
    [search release];''',
         '''    if (!settingsNav || !msgNav || !searchNav) {
        if (settingsNav) [settingsNav release];
        if (msgNav) [msgNav release];
        if (searchNav) [searchNav release];
        [msg release];
        [search release];
        return vc;
    }
    // settings is from a class method (+0 autoreleased); the navigation controller
    // retains it. Do NOT release it here, or it is over-released once the pool
    // drains (that was the pure-black settings page).
    [msg release];
    [search release];'''),
        ('''    if (tabBar && MenkouResponds(tabBar, "selectIndex:")) {
        ((void (*)(id, SEL, long))objc_msgSend)(tabBar, sel_registerName("selectIndex:"), (long)index);
    }
}''',
         '''    if (tabBar && MenkouResponds(tabBar, "selectIndex:")) {
        ((void (*)(id, SEL, long))objc_msgSend)(tabBar, sel_registerName("selectIndex:"), (long)index);
    }
    if (index == 1 && !gMessageOpenStarted) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!gTabBarController || gMessageOpenStarted) return;
            NSArray *vcs = [gTabBarController viewControllers];
            if (vcs.count <= 1) return;
            id navObj = [vcs objectAtIndex:1];
            if (![navObj isKindOfClass:[UINavigationController class]]) return;
            id top = [(UINavigationController *)navObj topViewController];
            if ([top isKindOfClass:[MenkouMessageHostViewController class]]) MenkouMessageHostDidAppear(top);
        });
    }
}'''),
    ]
    for old, new in repls:
        assert old in s, old[:80]
        s = s.replace(old, new)
    p.write_text(s, encoding="utf-8")
    print("[apply_v13] MenkouTabBar.m patched")


def patch_glassbar():
    p = ROOT / "tweak" / "MenkouGlassBar.swift"
    s = p.read_text(encoding="utf-8")
    if "stackCount > 1" in s:
        print("[apply_v13] MenkouGlassBar.swift already patched")
        return
    old = '''        let selectedNav = tbc.selectedViewController as? UINavigationController
        let pushedHidesBar = selectedNav?.topViewController?.hidesBottomBarWhenPushed ?? false
        let nativeBarOffscreen = barFrame.minY >= height - 1 || barFrame.maxY <= 0
        let hidden = tbc.tabBar.isHidden || nativeBarOffscreen || pushedHidesBar || tbc.presentedViewController != nil'''
    new = '''        let selectedNav = tbc.selectedViewController as? UINavigationController
        let stackCount = selectedNav?.viewControllers.count ?? 0
        // Only treat hidesBottomBarWhenPushed as active when something is actually
        // pushed on top of a tab root; tab roots keep the custom glass bar visible.
        let pushedHidesBar = stackCount > 1 && (selectedNav?.topViewController?.hidesBottomBarWhenPushed ?? false)
        let nativeBarOffscreen = barFrame.minY >= height - 1 || barFrame.maxY <= 0
        let hidden = tbc.tabBar.isHidden || nativeBarOffscreen || pushedHidesBar || tbc.presentedViewController != nil'''
    assert old in s
    s = s.replace(old, new)
    p.write_text(s, encoding="utf-8")
    print("[apply_v13] MenkouGlassBar.swift patched")


def patch_packager():
    p = ROOT / "patch_ipa_v2.py"
    s = p.read_text(encoding="utf-8")
    if "def patch_branding" in s:
        print("[apply_v13] patch_ipa_v2.py already patched")
        return
    old = "import argparse, base64, hashlib, io, json, os, shutil, subprocess, sys, zipfile, struct"
    assert old in s
    s = s.replace(old, "import argparse, base64, hashlib, io, json, os, plistlib, shutil, subprocess, sys, zipfile, struct")
    anchor = "def replace_slot_dylib(app_dir: str, dylib_path: str):"
    assert anchor in s
    func = '''def patch_branding(app_dir: str):
    plist_path = os.path.join(app_dir, "Info.plist")
    with open(plist_path, "rb") as f:
        pl = plistlib.load(f)
    pl["CFBundleDisplayName"] = "萤石"
    pl["CFBundleName"] = "萤石"
    with open(plist_path, "wb") as f:
        plistlib.dump(pl, f, fmt=plistlib.FMT_BINARY)
    print("[branding] display name -> 萤石")
    b64_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "assets", "appicon.png.b64")
    raw = base64.b64decode(open(b64_path, "r", encoding="ascii").read().strip())
    im = Image.open(io.BytesIO(raw)).convert("RGB")
    w, h = im.size
    side = min(w, h)
    if w != h:
        left = (w - side) // 2
        top = (h - side) // 2
        im = im.crop((left, top, left + side, top + side))
    icons = {
        "icon.png": 60,
        "icon@2x.png": 120,
        "icon@3x.png": 180,
        "AppIcon60x60@2x.png": 120,
        "AppIcon76x76@2x~ipad.png": 152,
    }
    for name, size in icons.items():
        im.resize((size, size), Image.LANCZOS).save(os.path.join(app_dir, name), "PNG")
        print("[branding] icon", name, size)

'''
    s = s.replace(anchor, func + anchor)
    old_call = '''    patch_js(app_dir)
    patch_icons(app_dir, args.outdir)
    replace_slot_dylib(app_dir, args.dylib)'''
    new_call = '''    patch_js(app_dir)
    patch_icons(app_dir, args.outdir)
    patch_branding(app_dir)
    replace_slot_dylib(app_dir, args.dylib)'''
    assert old_call in s
    s = s.replace(old_call, new_call)
    p.write_text(s, encoding="utf-8")
    print("[apply_v13] patch_ipa_v2.py patched")


def main():
    b64 = ROOT / "assets" / "appicon.png.b64"
    assert b64.exists() and b64.stat().st_size > 1000, "assets/appicon.png.b64 missing (workflow downloads it first)"
    patch_tabbar()
    patch_glassbar()
    patch_packager()


if __name__ == "__main__":
    main()
