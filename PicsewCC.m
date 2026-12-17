#import <UIKit/UIKit.h>
#import <ReplayKit/ReplayKit.h>
#import <ControlCenterUIKit/CCUIToggleModule.h>
#import <ControlCenterUIKit/CCUIToggleViewController.h>
#import <ControlCenterUIKit/CCUIContentModuleContext.h>

// Safe design: this bundle only opens Apple's normal ReplayKit picker.
// It does not hook UIApplication/sendEvent, does not scan other windows,
// and does not call replayd/private stop APIs.

static UIButton *PCWFindPickerButton(UIView *root) {
    if ([root isKindOfClass:[UIButton class]]) return (UIButton *)root;
    for (UIView *child in root.subviews) {
        UIButton *button = PCWFindPickerButton(child);
        if (button) return button;
    }
    return nil;
}

static UIWindow *PCWActiveWindow(void) {
    UIApplication *application = UIApplication.sharedApplication;
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.activationState == UISceneActivationStateUnattached) continue;
        for (UIWindow *window in windowScene.windows) {
            if (window.isKeyWindow) return window;
        }
    }
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.hidden && window.alpha > 0.0 && window.windowLevel == UIWindowLevelNormal) return window;
        }
    }
    return nil;
}

@interface PCWReplayKitLauncher : NSObject
@property(nonatomic, strong) RPSystemBroadcastPickerView *picker;
+ (instancetype)shared;
- (void)presentStandardPicker;
@end

@implementation PCWReplayKitLauncher
+ (instancetype)shared {
    static PCWReplayKitLauncher *launcher;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ launcher = [PCWReplayKitLauncher new]; });
    return launcher;
}

- (void)presentStandardPicker {
    UIWindow *window = PCWActiveWindow();
    if (!window) {
        NSLog(@"[PicsewCC] no active window for ReplayKit picker");
        return;
    }

    RPSystemBroadcastPickerView *picker = [[RPSystemBroadcastPickerView alloc] initWithFrame:CGRectMake(-100, -100, 44, 44)];
    picker.showsMicrophoneButton = NO;
    picker.alpha = 0.01;
    self.picker = picker;
    [window addSubview:picker];
    [picker layoutIfNeeded];

    UIButton *button = PCWFindPickerButton(picker);
    if (!button) {
        NSLog(@"[PicsewCC] ReplayKit picker button unavailable");
        [picker removeFromSuperview];
        self.picker = nil;
        return;
    }

    // This opens the standard Apple recording-provider sheet. The user selects
    // Picsew and taps Start Recording there; no private UI automation is used.
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [picker removeFromSuperview];
        if (self.picker == picker) self.picker = nil;
    });
}
@end

@interface PicsewCC : CCUIToggleModule {
    BOOL _selected;
}
@end

@implementation PicsewCC
- (UIImage *)iconGlyph {
    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    UIImage *image = [UIImage imageNamed:@"Icon" inBundle:bundle compatibleWithTraitCollection:nil];
    return image ?: [UIImage systemImageNamed:@"record.circle"];
}

- (UIImage *)selectedIconGlyph {
    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    UIImage *image = [UIImage imageNamed:@"Icon" inBundle:bundle compatibleWithTraitCollection:nil];
    return image ?: [UIImage systemImageNamed:@"record.circle.fill"];
}

- (UIColor *)selectedColor { return UIColor.systemRedColor; }
- (BOOL)isSelected { return _selected; }

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    [super refreshState];
    if (!selected) return;

    // Dismiss the compact CC overlay first, then open the normal ReplayKit UI.
    if ([self.contentModuleContext respondsToSelector:@selector(dismissModule)]) {
        [self.contentModuleContext dismissModule];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[PCWReplayKitLauncher shared] presentStandardPicker];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_selected = NO;
        [self refreshState];
    });
}
@end
