#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Install the native SwiftUI Liquid Glass tab bar on a UITabBarController.
// The pointer is passed as void * so the Swift side can use @_cdecl without
// importing an Objective-C class of the same name.
void MenkouInstallGlassBar(void *tabBarController);

// Select a tab from the Swift bar (0 = 萤石, 1 = 消息, 2 = 设置, 3 = 搜索).
void MenkouSelectTab(NSInteger index);

// Current message unread badge text for tab index 1 (empty string = hidden).
NSString *MenkouCurrentMessageBadgeText(void);