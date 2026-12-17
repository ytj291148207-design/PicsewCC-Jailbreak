#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static CFTimeInterval PCWLastTouchPost = 0;
static NSString * const PCWTouchNotification = @"com.minis.picsewcc.touch";

%hook UIApplication
- (void)sendEvent:(UIEvent *)event {
    %orig;
    if (!event || event.type != UIEventTypeTouches) return;
    BOOL hasRealTouch = NO;
    for (UITouch *touch in event.allTouches) {
        if (touch.phase == UITouchPhaseBegan || touch.phase == UITouchPhaseMoved ||
            touch.phase == UITouchPhaseEnded || touch.phase == UITouchPhaseCancelled) {
            hasRealTouch = YES;
            break;
        }
    }
    if (!hasRealTouch) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - PCWLastTouchPost < 0.20) return;
    PCWLastTouchPost = now;
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)PCWTouchNotification, NULL, NULL, YES);
}
%end
