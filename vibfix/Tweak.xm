#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <QuartzCore/QuartzCore.h>

static CFTimeInterval gLastVibrate = 0;

%hookf(void, AudioServicesPlaySystemSound, SystemSoundID soundID) {
    if (soundID == kSystemSoundID_Vibrate) {
        CFTimeInterval now = CACurrentMediaTime();
        if (gLastVibrate > 0 && now - gLastVibrate < 0.9) return;
        gLastVibrate = now;
    }
    %orig;
}
