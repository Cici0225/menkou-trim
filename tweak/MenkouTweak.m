#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

static IMP origSetConfig = NULL;
static IMP origTabbarVC = NULL;

static id msg0(id obj, const char *name) {
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel_registerName(name));
}
static id msgC(id obj, const char *name) {
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel_registerName(name));
}
static id msg1(id obj, const char *name, id a) {
    return ((id (*)(id, SEL, id))objc_msgSend)(obj, sel_registerName(name), a);
}
static BOOL msgBool0(id obj, const char *name) {
    return ((BOOL (*)(id, SEL))objc_msgSend)(obj, sel_registerName(name));
}

static NSString *tabbarGearPath(BOOL dark) {
    NSString *bundlePath = [[NSBundle mainBundle] pathForResource:@"YSTabbarModule" ofType:@"bundle"];
    if (!bundlePath) return nil;
    NSBundle *b = [NSBundle bundleWithPath:bundlePath];
    return [b pathForResource:(dark ? @"tabIcon_dark4" : @"tabIcon4") ofType:@"json"];
}

static id createSettingsViewController(void) {
    Class wrapper = objc_getClass("RNVCWapper");
    if (!wrapper) return nil;

    id user = nil;
    Class userCls = objc_getClass("YSUserInfo");
    if (userCls && [userCls respondsToSelector:sel_registerName("getInstance")]) {
        user = msgC((id)userCls, "getInstance");
    }
    NSString *sessionId = nil;
    NSString *userName = nil;
    if (user) {
        if ([user respondsToSelector:sel_registerName("sessionId")]) sessionId = msg0(user, "sessionId");
        if ([user respondsToSelector:sel_registerName("userName")]) userName = msg0(user, "userName");
        if (![sessionId isKindOfClass:[NSString class]]) sessionId = @"";
        if (![userName isKindOfClass:[NSString class]]) userName = @"";
    } else {
        sessionId = @"";
        userName = @"";
    }

    BOOL isStarTheme = NO;
    Class themeCls = objc_getClass("YSAppThemeManager");
    if (themeCls && [themeCls respondsToSelector:sel_registerName("shareInstance")]) {
        id tm = msgC((id)themeCls, "shareInstance");
        if (tm && [tm respondsToSelector:sel_registerName("isStarTheme")]) {
            isStarTheme = msgBool0(tm, "isStarTheme");
        }
    }

    NSDictionary *extra = @{
        @"isLogin": @(sessionId.length > 0),
        @"userName": userName,
        @"isStarTheme": @(isStarTheme),
        @"sessionId": sessionId,
        @"fromKey": @"MenkouSettingsTab"
    };

    SEL sBiz = sel_registerName("pageCommonRNViewControllerWithBiz:andEntry:andParams:");
    if ([wrapper respondsToSelector:sBiz]) {
        id vc = ((id (*)(id, SEL, id, id, id))objc_msgSend)((id)wrapper, sBiz, @"ModuleMySetting", @"setting", extra);
        if (vc) return vc;
    }
    SEL s1 = sel_registerName("pageCommonRNViewControllerWithParams:");
    if ([wrapper respondsToSelector:s1]) {
        NSMutableDictionary *params = [extra mutableCopy];
        params[@"biz"] = @"ModuleMySetting";
        params[@"entry"] = @"setting";
        return msg1((id)wrapper, "pageCommonRNViewControllerWithParams:", [params copy]);
    }
    return nil;
}

static id hookTabbarVC(id self, SEL _cmd) {
    id vc = ((id (*)(id, SEL))origTabbarVC)(self, _cmd);
    if (![vc isKindOfClass:[UITabBarController class]]) return vc;

    NSArray *old = [vc viewControllers];
    id home = old.count > 0 ? old[0] : nil;
    id settings = createSettingsViewController();
    if (!home || !settings) return vc;

    Class navCls = objc_getClass("YSNavigationViewController");
    if (!navCls) navCls = [UINavigationController class];
    SEL initSel = sel_registerName("initWithRootViewController:");
    id nav = nil;
    if (navCls && class_getInstanceMethod(navCls, initSel)) {
        id allocNav = msg0((id)navCls, "alloc");
        if (allocNav) nav = msg1(allocNav, "initWithRootViewController:", settings);
    }
    if (!nav) return vc;

    [vc setViewControllers:@[home, nav] animated:NO];
    [vc setSelectedIndex:0];
    return vc;
}

static id pickSecondItem(NSArray *items) {
    id second = nil;
    for (id it in items) {
        id t = nil;
        @try { t = [it valueForKey:@"title"]; } @catch (NSException *e) { (void)e; }
        if ([t isKindOfClass:[NSString class]] && [t isEqualToString:@"我的"]) {
            second = it;
            break;
        }
    }
    if (!second && items.count > 1) second = items.lastObject;
    return second;
}

static void hookSetConfig(id self, SEL _cmd, id config) {
    if (config) {
        @try {
            NSArray *items = [config valueForKey:@"tabitems"];
            if ([items isKindOfClass:[NSArray class]] && items.count > 0) {
                id first = items.firstObject;
                id second = pickSecondItem(items);
                if (!second || second == first) {
                    Class itemCls = objc_getClass("YSTabbarItemConfig");
                    if (itemCls) second = [[itemCls alloc] init];
                }
                if (second) {
                    [second setValue:@"设置" forKey:@"title"];
                    NSString *gear = tabbarGearPath(NO);
                    NSString *gearDark = tabbarGearPath(YES);
                    if (gear) [second setValue:gear forKey:@"jsonPath"];
                    if (gearDark) [second setValue:gearDark forKey:@"darkJsonPath"];
                    [second setValue:@"" forKey:@"iconUrl"];
                    [second setValue:@"" forKey:@"normalImageName"];
                    [second setValue:@"" forKey:@"selectImageName"];
                    NSMutableArray *newItems = [NSMutableArray arrayWithObject:first];
                    if (second != first) [newItems addObject:second];
                    [config setValue:[newItems copy] forKey:@"tabitems"];
                }
            }
        } @catch (NSException *e) { (void)e; }
    }
    ((void (*)(id, SEL, id))origSetConfig)(self, _cmd, config);
}

__attribute__((constructor)) static void MenkouTweakInit(void) {
    @autoreleasepool {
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
}
