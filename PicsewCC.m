#import <UIKit/UIKit.h>
#import <ControlCenterUIKit/CCUIToggleModule.h>
#import <objc/message.h>

// Minimal CCSupport module. Subclass the stock CCUIToggleModule only:
// no custom CC protocols/view controllers, no global UIApplication hooks,
// no cross-process touch monitoring, and no replayd private calls.

static UIWindow *PCWActiveWindow(void) {
    UIApplication *application = UIApplication.sharedApplication;
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.activationState != UISceneActivationStateForegroundActive) continue;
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

static UIButton *PCWFindPickerButton(UIView *view) {
    if ([view isKindOfClass:[UIButton class]]) return (UIButton *)view;
    for (UIView *child in view.subviews) {
        UIButton *button = PCWFindPickerButton(child);
        if (button) return button;
    }
    return nil;
}

static void PCWOpenStandardPicker(void) {
    UIWindow *window = PCWActiveWindow();
    if (!window) {
        NSLog(@"[PicsewCC] no active window; picker not opened");
        return;
    }

    Class pickerClass = NSClassFromString(@"RPSystemBroadcastPickerView");
    if (!pickerClass) {
        NSLog(@"[PicsewCC] ReplayKit picker class unavailable");
        return;
    }
    UIView *picker = [[pickerClass alloc] initWithFrame:CGRectMake(-96.0, -96.0, 48.0, 48.0)];
    if ([picker respondsToSelector:@selector(setShowsMicrophoneButton:)]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(picker, @selector(setShowsMicrophoneButton:), NO);
    }
    picker.alpha = 0.02;
    [window addSubview:picker];
    [picker layoutIfNeeded];

    UIButton *button = PCWFindPickerButton(picker);
    if (!button) {
        NSLog(@"[PicsewCC] ReplayKit picker control unavailable");
        [picker removeFromSuperview];
        return;
    }

    // Invoke only the picker view's own public UIControl action. This asks iOS
    // to show its normal provider-selection sheet; user confirmation remains.
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [picker removeFromSuperview];
    });
}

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

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PCWOpenStandardPicker();
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_selected = NO;
        [self refreshState];
    });
}
@end
