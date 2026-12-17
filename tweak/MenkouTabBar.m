#import "MenkouBridge.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <UIKit/UIKit.h>

// Four-tab layout:
//   0 萤石 (original home nav)
//   1 消息 (YSMessageListViewController)
//   2 设置 (ModuleMySetting/setting RN, same as v9)
//   3 搜索 (YSSearchGroupResourceCtrller)
//
// The original YSAnimatedTabbar stays as the UITabBarController's real tabBar
// (so layout, safe area, hidesBottomBarWhenPushed and all system behaviour stay
// untouched), but it is made transparent. A native SwiftUI Liquid Glass bar is
// overlaid on top and drives setSelectedIndex:.

static UITabBarController *gTabBarController = nil;
static id gSearchDelegate = nil;
static NSString *gMessageBadgeText = nil;

static IMP origSetConfig = NULL;
static IMP origTabbarVC = NULL;
static IMP origShowBadge = NULL;
static IMP origHideTabItem = NULL;
static IMP origHideTabItemRedDot = NULL;
static IMP origDismissSelf = NULL;

static inline id MenkouMsg0(id obj, const char *name) {
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel_registerName(name));
}
static inline id MenkouMsg1(id obj, const char *name, id a) {
    return ((id (*)(id, SEL, id))objc_msgSend)(obj, sel_registerName(name), a);
}
static inline BOOL MenkouResponds(id obj, const char *name) {
    return obj && [obj respondsToSelector:sel_registerName(name)];
}

static NSString *MenkouTabIconPath(BOOL dark, int index) {
    NSBundle *mainBundle = [NSBundle mainBundle];
    NSString *bundlePath = [mainBundle pathForResource:@"YSTabbarModule" ofType:@"bundle"];
    if (!bundlePath.length) return nil;
    NSBundle *b = [NSBundle bundleWithPath:bundlePath];
    if (!b) return nil;
    NSString *resource = [NSString stringWithFormat:@"%@%d", dark ? @"tabIcon_dark" : @"tabIcon", index];
    return [b pathForResource:resource ofType:@"json"];
}

static id MenkouMakeItem(NSString *title, int iconIndex) {
    Class cls = objc_getClass("YSTabbarItemConfig");
    if (!cls) return nil;
    id item = [[cls alloc] init];
    if (!item) return nil;
    @try {
        [item setValue:title forKey:@"title"];
        NSString *json = MenkouTabIconPath(NO, iconIndex);
        NSString *jsonDark = MenkouTabIconPath(YES, iconIndex);
        if (json) [item setValue:json forKey:@"jsonPath"];
        if (jsonDark) [item setValue:jsonDark forKey:@"darkJsonPath"];
        [item setValue:@"" forKey:@"iconUrl"];
        [item setValue:@"" forKey:@"normalImageName"];
        [item setValue:@"" forKey:@"selectImageName"];
    } @catch (NSException *e) {
        (void)e;
    }
    return item; // caller owns
}

static id MenkouCreateSettingsViewController(void) {
    Class wrapper = objc_getClass("RNVCWapper");
    if (!wrapper) return nil;

    id user = nil;
    Class userCls = objc_getClass("YSUserInfo");
    if (userCls && [userCls respondsToSelector:sel_registerName("getInstance")]) {
        user = MenkouMsg0((id)userCls, "getInstance");
    }
    NSString *sessionId = @"";
    NSString *userName = @"";
    if (user) {
        if (MenkouResponds(user, "sessionId")) {
            id t = MenkouMsg0(user, "sessionId");
            if ([t isKindOfClass:[NSString class]]) sessionId = t;
        }
        if (MenkouResponds(user, "userName")) {
            id t = MenkouMsg0(user, "userName");
            if ([t isKindOfClass:[NSString class]]) userName = t;
        }
    }

    BOOL isStarTheme = NO;
    Class themeCls = objc_getClass("YSAppThemeManager");
    if (themeCls && [themeCls respondsToSelector:sel_registerName("shareInstance")]) {
        id tm = MenkouMsg0((id)themeCls, "shareInstance");
        if (tm && MenkouResponds(tm, "isStarTheme")) {
            isStarTheme = ((BOOL (*)(id, SEL))objc_msgSend)(tm, sel_registerName("isStarTheme"));
        }
    }

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    params[@"isLogin"] = @(sessionId.length > 0);
    params[@"userName"] = userName;
    params[@"isStarTheme"] = @(isStarTheme);
    params[@"sessionId"] = sessionId;
    params[@"fromKey"] = @"MenkouSettingsTab";
    params[@"biz"] = @"ModuleMySetting";
    params[@"entry"] = @"setting";

    SEL sBiz = sel_registerName("pageCommonRNViewControllerWithBiz:andEntry:andParams:");
    if ([wrapper respondsToSelector:sBiz]) {
        id vc = ((id (*)(id, SEL, id, id, id))objc_msgSend)((id)wrapper, sBiz, @"ModuleMySetting", @"setting", params);
        if (vc) return vc;
    }
    SEL s1 = sel_registerName("pageCommonRNViewControllerWithParams:");
    if ([wrapper respondsToSelector:s1]) {
        return MenkouMsg1((id)wrapper, "pageCommonRNViewControllerWithParams:", params);
    }
    return nil;
}

static id MenkouCreateMessageViewController(void) {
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

static id MenkouNavigationWithRoot(id root) {
    if (!root) return nil;
    Class navCls = objc_getClass("YSNavigationViewController");
    if (!navCls) navCls = [UINavigationController class];
    if (!navCls) return nil;
    SEL initSel = sel_registerName("initWithRootViewController:");
    if (!class_getInstanceMethod(navCls, initSel)) return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)([navCls alloc], initSel, root); // caller owns
}

#pragma mark - Search delegate proxy

@interface MenkouSearchDelegate : NSObject {
    id _home;
    id _searchController;
    UITabBarController *_tabBarController;
}
- (instancetype)initWithHome:(id)home
            searchController:(id)searchController
           tabBarController:(UITabBarController *)tabBarController;
@end

@implementation MenkouSearchDelegate

- (instancetype)initWithHome:(id)home
            searchController:(id)searchController
           tabBarController:(UITabBarController *)tabBarController {
    self = [super init];
    if (self) {
        _home = home;
        _searchController = searchController;
        _tabBarController = tabBarController;
    }
    return self;
}

- (void)forwardResultToHome:(SEL)cmd arg:(id)arg {
    // Make the home tab visible first so the home controller's push/present
    // happens on a controller that is actually in the window.
    if (_tabBarController && _tabBarController.selectedIndex != 0) {
        [_tabBarController setSelectedIndex:0];
    }
    if (_home && [_home respondsToSelector:cmd]) {
        ((void (*)(id, SEL, id, id))objc_msgSend)(_home, cmd, _searchController, arg);
    }
}

- (void)searchGroupResourceCtrller:(id)ctrller didSelectGroup:(id)group {
    (void)ctrller;
    [self forwardResultToHome:_cmd arg:group];
}
- (void)searchGroupResourceCtrller:(id)ctrller didSelectCamResource:(id)resource {
    (void)ctrller;
    [self forwardResultToHome:_cmd arg:resource];
}
- (void)searchGroupResourceCtrller:(id)ctrller didSelectAIResource:(id)resource {
    (void)ctrller;
    [self forwardResultToHome:_cmd arg:resource];
}
- (void)searchGroupResourceCtrller:(id)ctrller didSelectAIEvent:(id)event {
    (void)ctrller;
    [self forwardResultToHome:_cmd arg:event];
}
- (void)searchGroupResourceCtrller:(id)ctrller didSelectHelp:(id)help {
    (void)ctrller;
    [self forwardResultToHome:_cmd arg:help];
}
- (void)searchGroupResourceCtrller:(id)ctrller didSelectScene:(id)scene {
    (void)ctrller;
    [self forwardResultToHome:_cmd arg:scene];
}
@end

#pragma mark - Message badge state

static void MenkouUpdateBadgeFromValue(NSInteger value) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MenkouUpdateBadgeFromValue(value);
        });
        return;
    }
    NSString *text = @"";
    if (value > 0) {
        if (value >= 100) text = @"99+";
        else text = [NSString stringWithFormat:@"%ld", (long)value];
    }
    if (gMessageBadgeText && [gMessageBadgeText isEqualToString:text]) return;
    [text retain];
    [gMessageBadgeText release];
    gMessageBadgeText = text;
}

static NSString *MenkouExtractLabelText(UIView *view) {
    if (!view) return nil;
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *t = [(UILabel *)view text];
        if (t.length) return t;
    }
    for (UIView *sub in view.subviews) {
        NSString *t = MenkouExtractLabelText(sub);
        if (t.length) return t;
    }
    return nil;
}

NSString *MenkouCurrentMessageBadgeText(void) {
    if (gMessageBadgeText.length > 0) return gMessageBadgeText;

    // Fallback: read the original badge view at zero-based tab index 1.
    Class cfgCls = objc_getClass("YSBadgeConfig");
    if (cfgCls && [cfgCls respondsToSelector:sel_registerName("shareInstance")]) {
        id cfg = MenkouMsg0((id)cfgCls, "shareInstance");
        if (cfg) {
            id dic = [cfg valueForKey:@"badgeImageViewDic"];
            if ([dic isKindOfClass:[NSDictionary class]]) {
                id v = [dic objectForKey:@1];
                if ([v isKindOfClass:[UIView class]]) {
                    UIView *uv = (UIView *)v;
                    if (!uv.isHidden && uv.superview != nil) {
                        NSString *t = MenkouExtractLabelText(uv);
                        if (t.length) return t;
                    }
                }
            }
            id redDic = [cfg valueForKey:@"redDotImageViewDic"];
            if ([redDic isKindOfClass:[NSDictionary class]]) {
                // redDotImageViewDic is keyed by 1-based tab order: 2 = 消息.
                id v = [redDic objectForKey:@2];
                if ([v isKindOfClass:[UIView class]]) {
                    UIView *uv = (UIView *)v;
                    if (!uv.isHidden && uv.superview != nil) {
                        NSString *t = MenkouExtractLabelText(uv);
                        if (t.length) return t;
                    }
                }
            }
        }
    }
    return @"";
}

void MenkouSelectTab(NSInteger index) {
    if (!gTabBarController) return;
    if (index < 0 || index >= 4) return;
    UITabBarController *tbc = gTabBarController;
    [tbc setSelectedIndex:(NSUInteger)index];
    id tabBar = [tbc tabBar];
    if (tabBar && MenkouResponds(tabBar, "selectIndex:")) {
        ((void (*)(id, SEL, long))objc_msgSend)(tabBar, sel_registerName("selectIndex:"), (long)index);
    }
}

#pragma mark - Hooks

static void hookSetConfig(id self, SEL _cmd, id config) {
    @try {
        if (config) {
            NSArray *titles = @[ @"萤石", @"消息", @"设置", @"搜索" ];
            // prune_v8 keeps tabIcon0 (house) and tabIcon4 (gear) only; the
            // legacy bar is hidden, so all non-settings items safely point at 0.
            int icons[4] = { 0, 0, 4, 0 };
            NSMutableArray *newItems = [NSMutableArray arrayWithCapacity:4];
            for (int i = 0; i < 4; i++) {
                id item = MenkouMakeItem(titles[i], icons[i]);
                if (item) {
                    [newItems addObject:item];
                    [item release];
                }
            }
            if (newItems.count == 4) {
                [config setValue:[NSArray arrayWithArray:newItems] forKey:@"tabitems"];
            }
        }
    } @catch (NSException *e) {
        (void)e;
    }
    if (origSetConfig) ((void (*)(id, SEL, id))origSetConfig)(self, _cmd, config);
    @try {
        if ([self isKindOfClass:[UITabBar class]]) {
            [(UITabBar *)self setAlpha:0.0];
            [(UITabBar *)self setUserInteractionEnabled:NO];
        }
    } @catch (NSException *e) {
        (void)e;
    }
}

static id hookTabbarVC(id self, SEL _cmd) {
    id vc = ((id (*)(id, SEL))origTabbarVC)(self, _cmd);
    if (![vc isKindOfClass:[UITabBarController class]]) return vc;

    UITabBarController *tbc = (UITabBarController *)vc;
    NSArray *old = [tbc viewControllers];
    id home = old.count > 0 ? [old objectAtIndex:0] : nil;
    id settings = MenkouCreateSettingsViewController();
    if (!home || !settings) {
        if (settings) [settings release];
        return vc;
    }

    id msg = MenkouCreateMessageViewController();
    Class searchCls = objc_getClass("YSSearchGroupResourceCtrller");
    id search = searchCls ? [[searchCls alloc] init] : nil;
    if (!msg || !search) {
        if (msg) [msg release];
        if (search) [search release];
        [settings release];
        return vc;
    }

    id settingsNav = MenkouNavigationWithRoot(settings);
    id msgNav = MenkouNavigationWithRoot(msg);
    id searchNav = MenkouNavigationWithRoot(search);
    if (!settingsNav || !msgNav || !searchNav) {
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
    [search release];

    // Keep the message page's own navigation bar visible.
    if ([msgNav isKindOfClass:[UINavigationController class]]) {
        [(UINavigationController *)msgNav setNavigationBarHidden:NO animated:NO];
    }

    MenkouSearchDelegate *proxy = [[MenkouSearchDelegate alloc] initWithHome:home
                                                            searchController:search
                                                           tabBarController:tbc];
    if (MenkouResponds(search, "setDelegate:")) {
        MenkouMsg1(search, "setDelegate:", proxy);
    }
    [gSearchDelegate release];
    gSearchDelegate = proxy; // retained

    gTabBarController = tbc;

    NSArray *controllers = @[ home, msgNav, settingsNav, searchNav ];
    [tbc setViewControllers:controllers animated:NO];
    [msgNav release];
    [settingsNav release];
    [searchNav release];

    [tbc setSelectedIndex:0];

    // Hide the legacy custom tab bar, keep its frame/safe area alive.
    UITabBar *legacyBar = [tbc tabBar];
    legacyBar.alpha = 0.0;
    legacyBar.userInteractionEnabled = NO;

    // Install the SwiftUI Liquid Glass bar overlay.
    MenkouInstallGlassBar((void *)tbc);
    return vc;
}

static void hookShowBadge(id self, SEL _cmd, NSInteger value, NSInteger index) {
    if (index == 1) MenkouUpdateBadgeFromValue(value);
    if (origShowBadge) ((void (*)(id, SEL, NSInteger, NSInteger))origShowBadge)(self, _cmd, value, index);
}

static void hookHideTabItem(id self, SEL _cmd, NSInteger index, BOOL redPoint, NSInteger value) {
    if (index == 1) MenkouUpdateBadgeFromValue(value);
    if (origHideTabItem) ((void (*)(id, SEL, NSInteger, BOOL, NSInteger))origHideTabItem)(self, _cmd, index, redPoint, value);
}

static void hookHideTabItemRedDot(id self, SEL _cmd, NSInteger index, NSInteger count) {
    // This API is keyed by 1-based tab order: 2 = the second tab (消息).
    if (index == 2) MenkouUpdateBadgeFromValue(count);
    if (origHideTabItemRedDot) ((void (*)(id, SEL, NSInteger, NSInteger))origHideTabItemRedDot)(self, _cmd, index, count);
}

static void hookDismissSelf(id self, SEL _cmd) {
    if (gTabBarController) {
        NSArray *vcs = [gTabBarController viewControllers];
        if (vcs.count > 3) {
            id searchNav = [vcs objectAtIndex:3];
            id nav = MenkouResponds(self, "navigationController") ? MenkouMsg0(self, "navigationController") : nil;
            if (nav && nav == searchNav) {
                [gTabBarController setSelectedIndex:0];
                id tabBar = [gTabBarController tabBar];
                if (tabBar && MenkouResponds(tabBar, "selectIndex:")) {
                    ((void (*)(id, SEL, long))objc_msgSend)(tabBar, sel_registerName("selectIndex:"), 0L);
                }
                return;
            }
        }
    }
    if (origDismissSelf) ((void (*)(id, SEL))origDismissSelf)(self, _cmd);
}

static void MenkouInstallHook(Class cls, const char *selName, IMP replacement, IMP *origOut) {
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, sel_registerName(selName));
    if (!m) return;
    if (origOut) *origOut = method_getImplementation(m);
    method_setImplementation(m, replacement);
}

__attribute__((constructor)) static void MenkouTabBarInit(void) {
    @autoreleasepool {
        MenkouInstallHook(objc_getClass("YSTabbarTool"), "YSTabbarViewController", (IMP)hookTabbarVC, &origTabbarVC);
        MenkouInstallHook(objc_getClass("YSAnimatedTabbar"), "setConfig:", (IMP)hookSetConfig, &origSetConfig);
        MenkouInstallHook(objc_getClass("YSBadgeConfig"), "showBadgeWithValue:atTabItemIndex:", (IMP)hookShowBadge, &origShowBadge);
        MenkouInstallHook(objc_getClass("YSBadgeConfig"), "hideTabItem:redPoint:andValue:", (IMP)hookHideTabItem, &origHideTabItem);
        MenkouInstallHook(objc_getClass("YSBadgeConfig"), "hideTabItemRedDot:count:", (IMP)hookHideTabItemRedDot, &origHideTabItemRedDot);
        MenkouInstallHook(objc_getClass("YSSearchGroupResourceCtrller"), "dismissSelf", (IMP)hookDismissSelf, &origDismissSelf);
    }
}