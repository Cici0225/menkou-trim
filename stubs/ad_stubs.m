// Minimal ad SDK stub frameworks: export only the ObjC classes referenced by VideoGo.
// All unknown selectors resolve to a nil-returning no-op so calls are harmless.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static id mk_dummy_return_nil(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return nil;
}

@interface MKAdStubObject : NSObject
@end
@implementation MKAdStubObject

+ (BOOL)resolveInstanceMethod:(SEL)sel {
    class_addMethod(self, sel, (IMP)mk_dummy_return_nil, "v@:");
    return YES;
}

+ (BOOL)resolveClassMethod:(SEL)sel {
    class_addMethod(object_getClass(self), sel, (IMP)mk_dummy_return_nil, "v@:");
    return YES;
}

@end

@interface MKAdStubView : UIView
@end
@implementation MKAdStubView

+ (BOOL)resolveInstanceMethod:(SEL)sel {
    class_addMethod(self, sel, (IMP)mk_dummy_return_nil, "v@:");
    return YES;
}

+ (BOOL)resolveClassMethod:(SEL)sel {
    class_addMethod(object_getClass(self), sel, (IMP)mk_dummy_return_nil, "v@:");
    return YES;
}

@end

#ifdef STUB_KS
@interface KSAdBiddingAdV2Model : MKAdStubObject @end
@implementation KSAdBiddingAdV2Model @end
@interface KSAdSDKConfiguration : MKAdStubObject @end
@implementation KSAdSDKConfiguration @end
@interface KSAdSDKManager : MKAdStubObject @end
@implementation KSAdSDKManager @end
@interface KSSplashAdView : MKAdStubView @end
@implementation KSSplashAdView @end
#endif

#ifdef STUB_GDT
@interface GDTRewardVideoAd : MKAdStubObject @end
@implementation GDTRewardVideoAd @end
@interface GDTSDKConfig : MKAdStubObject @end
@implementation GDTSDKConfig @end
@interface GDTSplashAd : MKAdStubObject @end
@implementation GDTSplashAd @end
@interface GDTUnifiedBannerView : MKAdStubView @end
@implementation GDTUnifiedBannerView @end
#endif

#ifdef STUB_QM
@interface QuMengAdSDKConfiguration : MKAdStubObject @end
@implementation QuMengAdSDKConfiguration @end
@interface QuMengAdSDKManager : MKAdStubObject @end
@implementation QuMengAdSDKManager @end
@interface QuMengSplashAd : MKAdStubObject @end
@implementation QuMengSplashAd @end
#endif

#ifdef STUB_JT
NSString *JTAdSDKVersionStringValue = @"7.0.0";
@interface JTAdSDKConfiguration : MKAdStubObject @end
@implementation JTAdSDKConfiguration @end
@interface JTAdSDKManager : MKAdStubObject @end
@implementation JTAdSDKManager @end
@interface JTAdSlot : MKAdStubObject @end
@implementation JTAdSlot @end
@interface JTInterstitialAD : MKAdStubObject @end
@implementation JTInterstitialAD @end
@interface JTNativeAD : MKAdStubObject @end
@implementation JTNativeAD @end
@interface JTRewardAD : MKAdStubObject @end
@implementation JTRewardAD @end
@interface JTSplashAD : MKAdStubObject @end
@implementation JTSplashAD @end
#endif
