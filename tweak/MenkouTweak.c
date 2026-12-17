// MenkouTweak.c -- pure C Objective-C runtime tweak (no SDK headers required)
// 1) Replace the "我的" tab VC with ModuleMySetting/setting RN page
// 2) Force tab bar config to 2 items: [首页, 设置(齿轮图标)]

typedef void *id;
typedef void *Class;
typedef void *SEL;
typedef void *Method;
typedef void *IMP;

extern id objc_msgSend(id, SEL, ...);
extern Class objc_getClass(const char *name);
extern SEL sel_registerName(const char *name);
extern Method class_getInstanceMethod(Class cls, SEL name);
extern IMP method_getImplementation(Method m);
extern IMP method_setImplementation(Method m, IMP imp);

static IMP origSetConfig = 0;
static IMP origTabbarVC = 0;

static inline SEL sel(const char *n) { return sel_registerName(n); }

static inline id msg0(id o, const char *n) {
    return ((id (*)(id, SEL))objc_msgSend)(o, sel(n));
}
static inline id msg1(id o, const char *n, id a) {
    return ((id (*)(id, SEL, id))objc_msgSend)(o, sel(n), a);
}
static inline id msg2(id o, const char *n, id a, id b) {
    return ((id (*)(id, SEL, id, id))objc_msgSend)(o, sel(n), a, b);
}
static inline id msg3(id o, const char *n, id a, id b, id c) {
    return ((id (*)(id, SEL, id, id, id))objc_msgSend)(o, sel(n), a, b, c);
}
static inline void msgVoid2Bool(id o, const char *n, id a, int b) {
    ((void (*)(id, SEL, id, int))objc_msgSend)(o, sel(n), a, b);
}
static inline void msgVoid1Long(id o, const char *n, long a) {
    ((void (*)(id, SEL, long))objc_msgSend)(o, sel(n), a);
}
static inline int msgBool0(id o, const char *n) {
    return (int)((char (*)(id, SEL))objc_msgSend)(o, sel(n));
}
static inline int responds(id o, const char *n) {
    return (int)((char (*)(id, SEL, SEL))objc_msgSend)(o, sel("respondsToSelector:"), sel(n));
}
static inline int isKind(id o, Class c) {
    return (int)((char (*)(id, SEL, Class))objc_msgSend)(o, sel("isKindOfClass:"), c);
}
static inline id objAt(id o, unsigned long i) {
    return ((id (*)(id, SEL, unsigned long))objc_msgSend)(o, sel("objectAtIndex:"), i);
}
static inline unsigned long countOf(id a) {
    return (unsigned long)((unsigned long (*)(id, SEL))objc_msgSend)(a, sel("count"));
}
static inline unsigned long lengthOf(id s) {
    return (unsigned long)((unsigned long (*)(id, SEL))objc_msgSend)(s, sel("length"));
}

static id cstr(const char *s) {
    Class cls = objc_getClass("NSString");
    if (!cls) return 0;
    return msg1((id)cls, "stringWithUTF8String:", (id)(s ? s : ""));
}
static id mkDict(void) {
    Class cls = objc_getClass("NSMutableDictionary");
    if (!cls) return 0;
    return msg0((id)cls, "dictionary");
}
static id mkArray(void) {
    Class cls = objc_getClass("NSMutableArray");
    if (!cls) return 0;
    return msg0((id)cls, "array");
}
static void dictSet(id d, const char *key, id val) {
    if (!d || !val) return;
    id k = cstr(key);
    if (k) msg2(d, "setObject:forKey:", val, k);
}
static id kv(id obj, const char *key) {
    if (!obj) return 0;
    id k = cstr(key);
    if (!k) return 0;
    return msg1(obj, "valueForKey:", k);
}
static void kvSet(id obj, const char *key, id val) {
    if (!obj || !val) return;
    id k = cstr(key);
    if (k) msg2(obj, "setValue:forKey:", val, k);
}
static id nsnum(int v) {
    Class cls = objc_getClass("NSNumber");
    if (!cls) return 0;
    return ((id (*)(id, SEL, int))objc_msgSend)((id)cls, sel("numberWithInt:"), v);
}

static id tabbarGearPath(int dark) {
    Class bundleCls = objc_getClass("NSBundle");
    if (!bundleCls) return 0;
    id mainBundle = msg0((id)bundleCls, "mainBundle");
    id p = msg2(mainBundle, "pathForResource:ofType:", cstr("YSTabbarModule"), cstr("bundle"));
    if (!p) return 0;
    id b = msg1((id)bundleCls, "bundleWithPath:", p);
    if (!b) return 0;
    return msg2(b, "pathForResource:ofType:", cstr(dark ? "tabIcon_dark4" : "tabIcon4"), cstr("json"));
}

static id createSettingsViewController(void) {
    Class wrapper = objc_getClass("RNVCWapper");
    if (!wrapper) return 0;

    id user = 0;
    Class userCls = objc_getClass("YSUserInfo");
    if (userCls && responds((id)userCls, "getInstance")) {
        user = msg0((id)userCls, "getInstance");
    }
    id sessionId = cstr("");
    id userName = cstr("");
    Class strCls = objc_getClass("NSString");
    if (user) {
        if (responds(user, "sessionId")) {
            id t = msg0(user, "sessionId");
            if (t && strCls && isKind(t, strCls)) sessionId = t;
        }
        if (responds(user, "userName")) {
            id t = msg0(user, "userName");
            if (t && strCls && isKind(t, strCls)) userName = t;
        }
    }

    int isStarTheme = 0;
    Class themeCls = objc_getClass("YSAppThemeManager");
    if (themeCls && responds((id)themeCls, "shareInstance")) {
        id tm = msg0((id)themeCls, "shareInstance");
        if (tm && responds(tm, "isStarTheme")) isStarTheme = msgBool0(tm, "isStarTheme");
    }

    id params = mkDict();
    if (!params) return 0;
    dictSet(params, "biz", cstr("ModuleMySetting"));
    dictSet(params, "entry", cstr("setting"));
    dictSet(params, "isLogin", nsnum(lengthOf(sessionId) > 0));
    dictSet(params, "userName", userName);
    dictSet(params, "isStarTheme", nsnum(isStarTheme));
    dictSet(params, "sessionId", sessionId);
    dictSet(params, "fromKey", cstr("MenkouSettingsTab"));

    if (responds((id)wrapper, "pageCommonRNViewControllerWithParams:")) {
        return msg1((id)wrapper, "pageCommonRNViewControllerWithParams:", params);
    }
    if (responds((id)wrapper, "pageCommonRNViewControllerWithBiz:andEntry:andParams:")) {
        return msg3((id)wrapper, "pageCommonRNViewControllerWithBiz:andEntry:andParams:",
                    cstr("ModuleMySetting"), cstr("setting"), params);
    }
    return 0;
}

static id hookTabbarVC(id self, SEL _cmd) {
    id vc = ((id (*)(id, SEL))origTabbarVC)(self, _cmd);
    if (!vc || !isKind(vc, objc_getClass("UITabBarController"))) return vc;

    id old = msg0(vc, "viewControllers");
    id home = 0;
    if (old && isKind(old, objc_getClass("NSArray"))) {
        home = msg0(old, "firstObject");
    }
    id settings = createSettingsViewController();
    if (!home || !settings) return vc;

    Class navCls = objc_getClass("YSNavigationViewController");
    if (!navCls) navCls = objc_getClass("UINavigationController");
    if (!navCls) return vc;
    id nav = msg1(msg0((id)navCls, "alloc"), "initWithRootViewController:", settings);
    if (!nav) return vc;

    id arr = mkArray();
    if (!arr) return vc;
    msg1(arr, "addObject:", home);
    msg1(arr, "addObject:", nav);
    msgVoid2Bool(vc, "setViewControllers:animated:", arr, 0);
    msgVoid1Long(vc, "setSelectedIndex:", 0);
    return vc;
}

static void hookSetConfig(id self, SEL _cmd, id config) {
    if (config) {
        Class arrCls = objc_getClass("NSArray");
        Class strCls = objc_getClass("NSString");
        id items = kv(config, "tabitems");
        if (items && arrCls && isKind(items, arrCls)) {
            unsigned long n = countOf(items);
            if (n > 0) {
                id first = msg0(items, "firstObject");
                id second = 0;
                for (unsigned long i = 0; i < n; i++) {
                    id it = objAt(items, i);
                    id t = kv(it, "title");
                    if (t && strCls && isKind(t, strCls) && responds(t, "isEqualToString:")) {
                        int eq = (int)((char (*)(id, SEL, id))objc_msgSend)(t, sel("isEqualToString:"), cstr("我的"));
                        if (eq) { second = it; break; }
                    }
                }
                if (!second && n > 1) second = objAt(items, n - 1);
                if (!second || second == first) {
                    Class itemCls = objc_getClass("YSTabbarItemConfig");
                    if (itemCls) second = msg0(msg0((id)itemCls, "alloc"), "init");
                }
                if (second) {
                    kvSet(second, "title", cstr("设置"));
                    id gear = tabbarGearPath(0);
                    id gearDark = tabbarGearPath(1);
                    if (gear) kvSet(second, "jsonPath", gear);
                    if (gearDark) kvSet(second, "darkJsonPath", gearDark);
                    kvSet(second, "iconUrl", cstr(""));
                    kvSet(second, "normalImageName", cstr(""));
                    kvSet(second, "selectImageName", cstr(""));
                    id newItems = mkArray();
                    if (newItems) {
                        msg1(newItems, "addObject:", first);
                        if (second != first) msg1(newItems, "addObject:", second);
                        kvSet(config, "tabitems", newItems);
                    }
                }
            }
        }
    }
    if (origSetConfig) ((void (*)(id, SEL, id))origSetConfig)(self, _cmd, config);
}

__attribute__((constructor)) static void MenkouTweakInit(void) {
    Class tabTool = objc_getClass("YSTabbarTool");
    if (tabTool) {
        Method m = class_getInstanceMethod(tabTool, sel_registerName("YSTabbarViewController"));
        if (m) {
            origTabbarVC = method_getImplementation(m);
            method_setImplementation(m, (IMP)hookTabbarVC);
        }
    }
    Class tabbar = objc_getClass("YSAnimatedTabbar");
    if (tabbar) {
        Method m = class_getInstanceMethod(tabbar, sel_registerName("setConfig:"));
        if (m) {
            origSetConfig = method_getImplementation(m);
            method_setImplementation(m, (IMP)hookSetConfig);
        }
    }
}