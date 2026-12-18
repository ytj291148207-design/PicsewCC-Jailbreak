#import <UIKit/UIKit.h>
#import <ControlCenterUIKit/CCUIToggleModule.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <notify.h>
#import <string.h>
#import <stdlib.h>
#import <dlfcn.h>
#import <AudioToolbox/AudioToolbox.h>

// Verified from Picsew.app/PlugIns/ScreenRecording.appex:
// CFBundleIdentifier = com.sugarmo.ScrollClip.ScreenRecording
static NSString * const kPicsewBroadcastExtension = @"com.sugarmo.ScrollClip.ScreenRecording";
static NSString * const kPCWSettingsPath = @"/var/mobile/Library/Preferences/com.minis.picsewcc.plist";
static NSString * const kPCWIconDirectory = @"/var/mobile/Library/Preferences/PicsewCC";
static const char kPCWIconChangedNotification[] = "com.minis.picsewcc.iconchanged";
static int gPCWIconToken = -1;

@protocol PCWReplayKitRecorder <NSObject>
+ (id)sharedRecorder;
- (void)setMicrophoneEnabled:(BOOL)enabled;
- (void)setCameraEnabled:(BOOL)enabled;
- (void)setupSystemBroadcastWithExtension:(NSString *)extensionBundleID handler:(void (^)(NSError *error))handler;
- (void)startSystemBroadcastWithHandler:(void (^)(NSError *error))handler;
- (void)stopSystemBroadcastWithHandler:(void (^)(id serviceInfo, NSError *error))handler;
@end

@protocol PCWRPDaemonProxy <NSObject>
- (void)stopSystemBroadcastWithHandler:(void (^)(NSError *error))handler;
@end

static id gPCWModule = nil;
static id<PCWReplayKitRecorder> gPCWRecorder = nil;
static BOOL gPCWRecordingActive = NO;
static BOOL gPCWSuppressSelection = NO;
static BOOL gPCWStartPending = NO;
static NSUInteger gPCWStartGeneration = 0;

#pragma mark - Settings

static CGFloat PCWConfiguredIconSize(void) {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kPCWSettingsPath];
    NSNumber *value = [dict[@"iconSize"] isKindOfClass:[NSNumber class]] ? dict[@"iconSize"] : nil;
    CGFloat size = value ? value.doubleValue : 24.0;
    if (size < 8.0 || size > 48.0) size = 24.0;
    return size;
}

static UIImage *PCWCropTransparentGlyph(UIImage *image) {
    CGImageRef cgImage = image.CGImage;
    if (!cgImage) return image;
    NSUInteger width = CGImageGetWidth(cgImage);
    NSUInteger height = CGImageGetHeight(cgImage);
    if (width < 2 || height < 2) return image;

    NSUInteger bytesPerRow = width;
    uint8_t *alpha = calloc(height * bytesPerRow, sizeof(uint8_t));
    if (!alpha) return image;
    CGContextRef context = CGBitmapContextCreate(alpha, width, height, 8, bytesPerRow, NULL, kCGImageAlphaOnly);
    if (!context) {
        free(alpha);
        return image;
    }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), cgImage);

    NSUInteger minX = width, minY = height, maxX = 0, maxY = 0;
    for (NSUInteger y = 0; y < height; y++) {
        for (NSUInteger x = 0; x < width; x++) {
            if (alpha[y * bytesPerRow + x] <= 3) continue;
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
        }
    }
    CGContextRelease(context);
    free(alpha);
    if (minX == width || minY == height) return image;

    CGRect crop = CGRectMake(minX, minY, maxX - minX + 1, maxY - minY + 1);
    CGImageRef cropped = CGImageCreateWithImageInRect(cgImage, crop);
    if (!cropped) return image;
    UIImage *result = [UIImage imageWithCGImage:cropped scale:image.scale orientation:image.imageOrientation];
    CGImageRelease(cropped);
    return result;
}

static UIImage *PCWResizeGlyph(UIImage *image) {
    if (!image) return nil;
    CGFloat pointSize = PCWConfiguredIconSize();
    CGSize canvas = CGSizeMake(pointSize, pointSize);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = UIScreen.mainScreen.scale;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:canvas format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGSize source = image.size;
        if (source.width <= 0.0 || source.height <= 0.0) return;
        CGFloat scale = MIN(pointSize / source.width, pointSize / source.height);
        CGSize drawSize = CGSizeMake(source.width * scale, source.height * scale);
        CGRect rect = CGRectMake((pointSize - drawSize.width) / 2.0, (pointSize - drawSize.height) / 2.0, drawSize.width, drawSize.height);
        [image drawInRect:rect];
    }];
}

#pragma mark - Custom glyph

static UIImage *PCWLoadCustomGlyph(void) {
    NSString *bundlePath = [[NSBundle bundleForClass:NSClassFromString(@"PicsewCC") ?: [NSObject class]] bundlePath];
    NSMutableArray<NSString *> *roots = [NSMutableArray array];
    if (bundlePath) [roots addObject:[bundlePath stringByAppendingPathComponent:@"CustomIcons"]];
    [roots addObject:kPCWIconDirectory];
    NSArray<NSArray *> *candidates = @[
        @[@"Icon@3x.png", @3.0],
        @[@"Glyph@3x.png", @3.0],
        @[@"Icon@2x.png", @2.0],
        @[@"Glyph@2x.png", @2.0],
        @[@"Icon.png", @1.0],
        @[@"Glyph.png", @1.0]
    ];
    for (NSString *customRoot in roots) {
        for (NSArray *candidate in candidates) {
            NSString *path = [customRoot stringByAppendingPathComponent:candidate[0]];
            NSData *data = [NSData dataWithContentsOfFile:path];
            if (!data) continue;
            UIImage *image = [UIImage imageWithData:data scale:[candidate[1] doubleValue]];
            if (image.CGImage) return image;
        }
    }
    return nil;
}

#pragma mark - Recording state

static void PCWUpdateTile(BOOL selected) {
    if (!gPCWModule) return;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ PCWUpdateTile(selected); });
        return;
    }
    gPCWSuppressSelection = YES;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(gPCWModule, @selector(setSelected:), selected);
    gPCWSuppressSelection = NO;
}

static void PCWFinishRecording(void) {
    gPCWRecordingActive = NO;
    gPCWStartPending = NO;
    gPCWStartGeneration++;
    gPCWRecorder = nil;
    PCWUpdateTile(NO);
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    NSLog(@"[PicsewCC] recording stopped");
}

#pragma mark - Stop

static void PCWStopViaDaemon(void (^completion)(NSError *error)) {
    Class daemonClass = NSClassFromString(@"RPDaemonProxy");
    if (daemonClass && [daemonClass respondsToSelector:@selector(daemonProxy)]) {
        id daemon = ((id (*)(id, SEL))objc_msgSend)(daemonClass, @selector(daemonProxy));
        if (daemon && [daemon respondsToSelector:@selector(stopSystemBroadcastWithHandler:)]) {
            [(id<PCWRPDaemonProxy>)daemon stopSystemBroadcastWithHandler:^(NSError *error) {
                if (completion) completion(error);
            }];
            return;
        }
    }
    if (completion) completion([NSError errorWithDomain:@"PicsewCC" code:1 userInfo:nil]);
}

static void PCWStopRecording(void) {
    __block BOOL completed = NO;
    void (^done)(NSError *) = ^(NSError *error) {
        if (completed) return;
        completed = YES;
        NSLog(@"[PicsewCC] stop broadcast result: %@", error ?: @"OK");
        dispatch_async(dispatch_get_main_queue(), ^{
            PCWFinishRecording();
        });
    };

    if (gPCWRecorder && [gPCWRecorder respondsToSelector:@selector(stopSystemBroadcastWithHandler:)]) {
        [gPCWRecorder stopSystemBroadcastWithHandler:^(id serviceInfo, NSError *error) {
            done(error);
        }];
    } else {
        PCWStopViaDaemon(done);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!completed) done(nil);
    });
}

#pragma mark - Recording state

static void PCWBeginRecording(void) {
    if (gPCWRecordingActive) return;
    gPCWStartPending = NO;
    gPCWRecordingActive = YES;
    PCWUpdateTile(YES);
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    NSLog(@"[PicsewCC] Picsew broadcast started");
}

#pragma mark - Start

static void PCWStartPicsewBroadcast(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen("/System/Library/Frameworks/ReplayKit.framework/ReplayKit", RTLD_LAZY);
    });
    Class recorderClass = NSClassFromString(@"RPScreenRecorder");
    if (!recorderClass || ![recorderClass respondsToSelector:@selector(sharedRecorder)]) {
        NSLog(@"[PicsewCC] RPScreenRecorder unavailable");
        PCWUpdateTile(NO);
        return;
    }

    id<PCWReplayKitRecorder> recorder = ((id (*)(id, SEL))objc_msgSend)(recorderClass, @selector(sharedRecorder));
    if (!recorder) {
        NSLog(@"[PicsewCC] RPScreenRecorder.sharedRecorder unavailable");
        PCWUpdateTile(NO);
        return;
    }
    gPCWRecorder = recorder;

    if ([recorder respondsToSelector:@selector(setMicrophoneEnabled:)]) {
        [recorder setMicrophoneEnabled:NO];
    }
    if ([recorder respondsToSelector:@selector(setCameraEnabled:)]) {
        [recorder setCameraEnabled:NO];
    }

    // RPScreenRecorder's private system-broadcast setup + start sequence used by
    // the system picker. Picsew's broadcast extension is selected by its verified
    // bundle identifier, so no provider picker UI is shown.
    [recorder setupSystemBroadcastWithExtension:kPicsewBroadcastExtension handler:^(NSError *setupError) {
        if (setupError) {
            NSLog(@"[PicsewCC] setup broadcast failed: %@", setupError);
            gPCWRecorder = nil;
            PCWUpdateTile(NO);
            return;
        }
        [recorder startSystemBroadcastWithHandler:^(NSError *startError) {
            if (startError) {
                NSLog(@"[PicsewCC] start broadcast failed: %@", startError);
                gPCWRecorder = nil;
                PCWUpdateTile(NO);
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                PCWBeginRecording();
            });
        }];
    }];
}

#pragma mark - Module

@interface PicsewCC : CCUIToggleModule {
    BOOL _selected;
}
@end

@implementation PicsewCC

- (instancetype)init {
    self = [super init];
    if (self) {
        gPCWModule = self;
        notify_register_dispatch(kPCWIconChangedNotification, &gPCWIconToken, dispatch_get_main_queue(), ^(__unused int token) {
            if (!gPCWModule) return;
            ((void (*)(id, SEL))objc_msgSend)(gPCWModule, @selector(reconfigureView));
            ((void (*)(id, SEL))objc_msgSend)(gPCWModule, @selector(refreshState));
            NSLog(@"[PicsewCC] icon refreshed by preference change");
        });
    }
    return self;
}

- (UIImage *)iconGlyph {
    UIImage *custom = PCWLoadCustomGlyph();
    if (custom) return PCWResizeGlyph(PCWCropTransparentGlyph(custom));
    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    UIImage *image = [UIImage imageNamed:@"Icon" inBundle:bundle compatibleWithTraitCollection:nil];
    return PCWResizeGlyph(PCWCropTransparentGlyph(image)) ?: [UIImage systemImageNamed:@"record.circle"];
}

- (UIImage *)selectedIconGlyph {
    UIImage *custom = PCWLoadCustomGlyph();
    if (custom) return PCWResizeGlyph(PCWCropTransparentGlyph(custom));
    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    UIImage *image = [UIImage imageNamed:@"Icon" inBundle:bundle compatibleWithTraitCollection:nil];
    return PCWResizeGlyph(PCWCropTransparentGlyph(image)) ?: [UIImage systemImageNamed:@"record.circle.fill"];
}

- (UIColor *)selectedColor { return UIColor.systemRedColor; }
- (BOOL)isSelected { return _selected; }

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    [super refreshState];
    if (gPCWSuppressSelection) return;

    if (!selected) {
        if (gPCWRecordingActive) {
            NSLog(@"[PicsewCC] second tap: stopping broadcast");
            PCWStopRecording();
            return;
        }
        if (gPCWStartPending) {
            gPCWStartPending = NO;
            gPCWStartGeneration++;
            NSLog(@"[PicsewCC] delayed start cancelled");
        }
        return;
    }
    if (gPCWRecordingActive || gPCWStartPending) return;

    // User asked for the broadcast to begin two seconds after tapping the tile.
    gPCWStartPending = YES;
    NSUInteger generation = ++gPCWStartGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!gPCWStartPending || generation != gPCWStartGeneration) return;
        gPCWStartPending = NO;
        PCWStartPicsewBroadcast();
    });
}
@end