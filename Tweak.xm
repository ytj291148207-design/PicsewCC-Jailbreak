#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <notify.h>

// Touches in any UIApplication process are reduced to a cheap Darwin notification.
// The CC module in SpringBoard restarts its idle countdown when it receives it.
// No CoreFoundation notification objects, private replayd calls, or UI scanning here.

static CFTimeInterval gLastTouchPost = 0;
static const char kPCWTouchNotification[] = "com.minis.picsewcc.touch";

%hook UIApplication
- (void)sendEvent:(UIEvent *)event {
    %orig;
    if (!event || event.type != UIEventTypeTouches) return;

    BOOL hasRealTouch = NO;
    for (UITouch *touch in event.allTouches) {
        UITouchPhase phase = touch.phase;
        if (phase == UITouchPhaseBegan || phase == UITouchPhaseMoved ||
            phase == UITouchPhaseEnded || phase == UITouchPhaseCancelled) {
            hasRealTouch = YES;
            break;
        }
    }
    if (!hasRealTouch) return;

    CFTimeInterval now = CACurrentMediaTime();
    if (now - gLastTouchPost < 0.20) return;
    gLastTouchPost = now;
    notify_post(kPCWTouchNotification);
}
%end
