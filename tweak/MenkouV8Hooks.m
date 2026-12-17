#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dispatch/dispatch.h>

static id msgObj(id obj, const char *name) {
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel_registerName(name));
}

static BOOL isBlockedBiz(NSString *biz) {
    if (![biz isKindOfClass:[NSString class]] || biz.length == 0) return NO;
    if ([biz hasPrefix:@"EzMall"] || [biz hasPrefix:@"DsEzMall"]) return YES;
    static NSSet *blocked = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        blocked = [[NSSet alloc] initWithArray:@[
            @"ModuleVasAd",
            @"ServiceAdvert",
            @"ServiceValueAdded",
            @"ModuleVasCard",
            @"ServicePreviewBanner",
            @"ServicePreviewBar",
            @"ServicePreviewOperation",
            @"ServiceCoupons",
            @"ServiceUserLabel"
        ]];
    });
    return [blocked containsObject:biz];
}

static UIViewController *makeTrimmedPlaceholderVC(void) {
    UIViewController *vc = [[[UIViewController alloc] init] autorelease];
    vc.view.backgroundColor = [UIColor colorWithWhite:0.96 alpha:1.0];
    UILabel *label = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    label.text = @"此页面已精简";
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = [UIColor colorWithWhite:0.45 alpha:1.0];
    label.font = [UIFont systemFontOfSize:15.0];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [label.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor]
    ]];
    return vc;
}

static id bizFromParams(id params) {
    if (![params isKindOfClass:[NSDictionary class]]) return nil;
    for (NSString *key in @[@"biz", @"bizName", @"moduleName", @"business"]) {
        id v = [params objectForKey:key];
        if ([v isKindOfClass:[NSString class]] && ((NSString *)v).length > 0) return v;
    }
    return nil;
}

static IMP origPageBiz = NULL;
static IMP origPageParams = NULL;
static IMP origEzvizRN = NULL;
static IMP origLoadRNView = NULL;

static id hookPageBiz(id self, SEL _cmd, id biz, id entry, id params) {
    if (isBlockedBiz(biz)) {
        NSLog(@"[Menkou] blocked RN page biz=%@", biz);
        return makeTrimmedPlaceholderVC();
    }
    return ((id (*)(id, SEL, id, id, id))origPageBiz)(self, _cmd, biz, entry, params);
}

static id hookPageParams(id self, SEL _cmd, id params) {
    id biz = bizFromParams(params);
    if (isBlockedBiz(biz)) {
        NSLog(@"[Menkou] blocked RN page params biz=%@", biz);
        return makeTrimmedPlaceholderVC();
    }
    return ((id (*)(id, SEL, id))origPageParams)(self, _cmd, params);
}

static id hookEzvizRN(id self, SEL _cmd, id params) {
    id biz = bizFromParams(params);
    if (isBlockedBiz(biz)) {
        NSLog(@"[Menkou] blocked RNVCWapper ezvizRN biz=%@", biz);
        return makeTrimmedPlaceholderVC();
    }
    return ((id (*)(id, SEL, id))origEzvizRN)(self, _cmd, params);
}

static void hookLoadRNView(id self, SEL _cmd) {
    id biz = nil;
    if ([self respondsToSelector:sel_registerName("biz")]) {
        biz = msgObj(self, "biz");
    }
    if (isBlockedBiz(biz)) {
        NSLog(@"[Menkou] blocked embedded RNView biz=%@", biz);
        return;
    }
    ((void (*)(id, SEL))origLoadRNView)(self, _cmd);
}

static void hookClassMethod(const char *className, const char *selName, IMP replacement, IMP *outOrig) {
    Class cls = objc_getClass(className);
    if (!cls) return;
    Method m = class_getClassMethod(cls, sel_registerName(selName));
    if (!m) {
        NSLog(@"[Menkou] class method not found: %s %s", className, selName);
        return;
    }
    if (outOrig) *outOrig = method_getImplementation(m);
    method_setImplementation(m, replacement);
}

static void installInstanceHook(const char *className, const char *selName, IMP replacement) {
    Class cls = objc_getClass(className);
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, sel_registerName(selName));
    if (!m) return;
    method_setImplementation(m, replacement);
}

static id hookNoop0(id self, SEL _cmd) { (void)self; (void)_cmd; return nil; }
static id hookNoop1(id self, SEL _cmd, id a) { (void)self; (void)_cmd; (void)a; return nil; }
static BOOL hookNo1(id self, SEL _cmd, id a) { (void)self; (void)_cmd; (void)a; return NO; }
static id hookNil(id self, SEL _cmd) { (void)self; (void)_cmd; return nil; }

static void installAdHooks(void) {
    // 开屏/配置/请求/横幅/浮标/激励视频全部短路
    installInstanceHook("YSAdvSDKSplashManager", "checkAD:", (IMP)hookNoop1);
    installInstanceHook("YSAdvSDKConfigManager", "getSplashShow:", (IMP)hookNo1);
    installInstanceHook("YSAdvSDKConfigManager", "loadAdvConfig", (IMP)hookNoop0);
    installInstanceHook("YSAdvSDKConfigManager", "getOpenRemindInfo", (IMP)hookNil);
    installInstanceHook("YSAdvSDKRequestManager", "apiGetAdvWithType:appReqId:andShowWidth:andShowHeight:success:failure:", (IMP)hookNoop0);
    installInstanceHook("YSAdvSDKViewManager", "showContainView:callback:", (IMP)hookNoop0);
    installInstanceHook("YSAdvSDKViewManager", "loadNativeAD:placeType:", (IMP)hookNoop0);
    installInstanceHook("YSAdvSDKViewManager", "loadNativeADWithWidth:placeType:width:", (IMP)hookNoop0);
    installInstanceHook("YSAdvSDKViewManager", "setNativeExpressADWidth:width:", (IMP)hookNoop0);
    installInstanceHook("YSAdvSDKManager", "clickAdv:", (IMP)hookNoop1);
    installInstanceHook("YSAdvSDKManager", "pushLoadUrlViewControllerWithUrl:useRedirectUrl:isFromStartUp:", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "apiGetGroupAdvertiseWithSuccess:failure:", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "apiGetLoadingTypeAdWithSuccess:failure:", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "apiGetRewardVideoAdvWithType:success:failure:", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "apiGetTwoFloorTypeAdWithSuccess:failure:", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "apiGetRealPlayPermanentWithSuccess:failure:", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "apiGetRealPlayV7PermanentWithSuccess:failure:", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "startRequsetRealAdvertise", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "startRequestV5RealFloatAdvertise", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "getRealAdvertise", (IMP)hookNil);
    installInstanceHook("YSAdvertiseManager", "getYSAdPresentBusinessIfNeedExposureAd", (IMP)hookNil);
    installInstanceHook("YSAdvertiseManager", "YSAdPresentBusinessRemoveAd", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "YSAdPresentBusinessReloadAd", (IMP)hookNoop0);
    installInstanceHook("YSAdvertiseManager", "YSAdPresentBusinessPermanentAd", (IMP)hookNoop0);
    installInstanceHook("DCUniAdManager", "requestAd", (IMP)hookNoop0);
    installInstanceHook("DCUniAdManager", "loadConfig", (IMP)hookNoop0);
}

static void installRNGuards(void) {
    hookClassMethod("RNVCWapper", "pageCommonRNViewControllerWithBiz:andEntry:andParams:", (IMP)hookPageBiz, &origPageBiz);
    hookClassMethod("RNVCWapper", "pageCommonRNViewControllerWithParams:", (IMP)hookPageParams, &origPageParams);
    hookClassMethod("RNVCWapper", "ezvizRNViewController:", (IMP)hookEzvizRN, &origEzvizRN);
    Class rnViewCls = objc_getClass("RNView");
    if (rnViewCls) {
        Method m = class_getInstanceMethod(rnViewCls, sel_registerName("loadRCTCustomView"));
        if (m) {
            origLoadRNView = method_getImplementation(m);
            method_setImplementation(m, (IMP)hookLoadRNView);
        }
    }
}

__attribute__((constructor)) static void MenkouV8HooksInit(void) {
    @autoreleasepool {
        installAdHooks();
        installRNGuards();
    }
}
