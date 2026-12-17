#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <notify.h>
#import <objc/runtime.h>

static CFTimeInterval PCWLastTouchPost = 0;
static const char PCWTouchNotification[] = "com.minis.picsewcc.touch";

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
    notify_post(PCWTouchNotification);
}
%end
