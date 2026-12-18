#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

extern void MSHookFunction(void *symbol, void *replace, void **result);

static void (*gOriginalAudioServicesPlaySystemSound)(SystemSoundID);
static CFTimeInterval gLastVibrate = 0;

static void PCWHookedAudioServicesPlaySystemSound(SystemSoundID soundID) {
    if (soundID == kSystemSoundID_Vibrate) {
        CFTimeInterval now = CACurrentMediaTime();
        if (gLastVibrate > 0 && now - gLastVibrate < 0.9) {
            return;
        }
        gLastVibrate = now;
    }
    if (gOriginalAudioServicesPlaySystemSound) {
        gOriginalAudioServicesPlaySystemSound(soundID);
    }
}

__attribute__((constructor)) static void PCWVibFixInit(void) {
    MSHookFunction((void *)AudioServicesPlaySystemSound,
                   (void *)PCWHookedAudioServicesPlaySystemSound,
                   (void **)&gOriginalAudioServicesPlaySystemSound);
}
