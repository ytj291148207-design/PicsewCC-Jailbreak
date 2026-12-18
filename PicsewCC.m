#import <UIKit/UIKit.h>
#import <ControlCenterUIKit/CCUIContentModule-Protocol.h>
#import <ControlCenterUIKit/CCUIContentModuleContext.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <notify.h>
#import <AudioToolbox/AudioToolbox.h>
#import <dlfcn.h>
#import <string.h>
#import <stdlib.h>

// Verified from Picsew.app/PlugIns/ScreenRecording.appex:
// CFBundleIdentifier = com.sugarmo.ScrollClip.ScreenRecording
static NSString * const kPicsewBroadcastExtension = @"com.sugarmo.ScrollClip.ScreenRecording";
static NSString * const kPCWSettingsPath = @"/var/mobile/Library/Preferences/com.minis.picsewcc.plist";
static NSString * const kPCWIconDirectory = @"/var/mobile/Library/Preferences/PicsewCC";
static const char kPCWIconChangedNotification[] = "com.minis.picsewcc.iconchanged";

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
static int gPCWIconToken = -1;

#pragma mark - Settings and glyph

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

static UIImage *PCWLoadCustomGlyph(void) {
    NSString *bundlePath = [[NSBundle bundleForClass:NSClassFromString(@"PicsewCCModule") ?: [NSObject class]] bundlePath];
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

static UIImage *PCWLoadGlyphForTile(void) {
    UIImage *image = PCWLoadCustomGlyph();
    if (!image) {
        NSBundle *bundle = [NSBundle bundleForClass:NSClassFromString(@"PicsewCCModule") ?: [NSObject class]];
        image = [UIImage imageNamed:@"Icon" inBundle:bundle compatibleWithTraitCollection:nil];
    }
    if (!image) return [UIImage systemImageNamed:@"record.circle"];
    return PCWResizeGlyph(PCWCropTransparentGlyph(image));
}

#pragma mark - Haptics / recording state

static void PCWVibrate(void) {
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
}

static void PCWSetTileActive(BOOL active) {
    if (!gPCWModule) return;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ PCWSetTileActive(active); });
        return;
    }
    ((void (*)(id, SEL, BOOL))objc_msgSend)(gPCWModule, @selector(setTileActive:), active);
}

static void PCWFinishRecording(void) {
    gPCWRecorder = nil;
    PCWSetTileActive(NO);
    PCWVibrate();
    NSLog(@"[PicsewCC] recording stopped");
}

static void PCWBeginRecording(void) {
    PCWSetTileActive(YES);
    PCWVibrate();
    NSLog(@"[PicsewCC] Picsew broadcast started");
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
        dispatch_async(dispatch_get_main_queue(), ^{ PCWFinishRecording(); });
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

#pragma mark - Start

static void PCWStartPicsewBroadcast(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen("/System/Library/Frameworks/ReplayKit.framework/ReplayKit", RTLD_LAZY);
    });
    Class recorderClass = NSClassFromString(@"RPScreenRecorder");
    if (!recorderClass || ![recorderClass respondsToSelector:@selector(sharedRecorder)]) {
        NSLog(@"[PicsewCC] RPScreenRecorder unavailable");
        PCWSetTileActive(NO);
        return;
    }

    id<PCWReplayKitRecorder> recorder = ((id (*)(id, SEL))objc_msgSend)(recorderClass, @selector(sharedRecorder));
    if (!recorder) {
        NSLog(@"[PicsewCC] RPScreenRecorder.sharedRecorder unavailable");
        PCWSetTileActive(NO);
        return;
    }
    gPCWRecorder = recorder;

    if ([recorder respondsToSelector:@selector(setMicrophoneEnabled:)]) [recorder setMicrophoneEnabled:NO];
    if ([recorder respondsToSelector:@selector(setCameraEnabled:)]) [recorder setCameraEnabled:NO];

    [recorder setupSystemBroadcastWithExtension:kPicsewBroadcastExtension handler:^(NSError *setupError) {
        if (setupError) {
            NSLog(@"[PicsewCC] setup broadcast failed: %@", setupError);
            gPCWRecorder = nil;
            PCWSetTileActive(NO);
            return;
        }
        [recorder startSystemBroadcastWithHandler:^(NSError *startError) {
            if (startError) {
                NSLog(@"[PicsewCC] start broadcast failed: %@", startError);
                gPCWRecorder = nil;
                PCWSetTileActive(NO);
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{ PCWBeginRecording(); });
        }];
    }];
}

#pragma mark - Tile UI

@class PCWModule;

@interface PCWTileController : UIViewController <CCUIContentModuleContentViewController>
@property (nonatomic, weak) PCWModule *module;
@property (nonatomic, strong) UIButton *tileButton;
@property (nonatomic, strong) UIImageView *glyphView;
@property (nonatomic, strong) NSLayoutConstraint *glyphWidth;
@property (nonatomic, strong) NSLayoutConstraint *glyphHeight;
@property (nonatomic, assign) BOOL recordingActive;
- (void)refreshGlyph;
@end

@interface PCWModule : NSObject <CCUIContentModule>
@property (nonatomic, strong) PCWTileController *tileController;
@property (nonatomic, strong) CCUIContentModuleContext *contentModuleContext;
@property (nonatomic, assign) BOOL recordingActive;
@property (nonatomic, assign) BOOL startPending;
@property (nonatomic, assign) NSUInteger startGeneration;
- (void)handleTileTap;
- (void)setTileActive:(BOOL)active;
@end

@implementation PCWTileController

- (CGFloat)preferredExpandedContentHeight { return 160.0; }
- (CGFloat)preferredExpandedContentWidth { return 360.0; }
- (BOOL)providesOwnPlatter { return NO; }
- (BOOL)shouldBeginTransitionToExpandedContentModule { return NO; }
- (BOOL)shouldFinishTransitionToExpandedContentModule { return YES; }
- (BOOL)canDismissPresentedContent { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;

    self.tileButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.tileButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.tileButton.accessibilityLabel = @"Picsew 长截图录制";
    [self.tileButton addTarget:self action:@selector(tileTapped) forControlEvents:UIControlEventTouchUpInside];

    self.glyphView = [[UIImageView alloc] initWithImage:PCWLoadGlyphForTile()];
    self.glyphView.translatesAutoresizingMaskIntoConstraints = NO;
    self.glyphView.contentMode = UIViewContentModeScaleAspectFit;
    self.glyphView.userInteractionEnabled = NO;
    [self.tileButton addSubview:self.glyphView];
    [self.view addSubview:self.tileButton];

    CGFloat size = PCWConfiguredIconSize();
    self.glyphWidth = [self.glyphView.widthAnchor constraintEqualToConstant:size];
    self.glyphHeight = [self.glyphView.heightAnchor constraintEqualToConstant:size];
    [NSLayoutConstraint activateConstraints:@[
        [self.tileButton.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tileButton.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tileButton.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.tileButton.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.glyphView.centerXAnchor constraintEqualToAnchor:self.tileButton.centerXAnchor],
        [self.glyphView.centerYAnchor constraintEqualToAnchor:self.tileButton.centerYAnchor],
        self.glyphWidth,
        self.glyphHeight
    ]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshGlyph];
}

- (void)refreshGlyph {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshGlyph]; });
        return;
    }
    self.glyphView.image = PCWLoadGlyphForTile();
    CGFloat size = PCWConfiguredIconSize();
    self.glyphWidth.constant = size;
    self.glyphHeight.constant = size;
    [self.view setNeedsLayout];
}

- (void)setRecordingActive:(BOOL)recordingActive {
    _recordingActive = recordingActive;
    self.glyphView.alpha = recordingActive ? 0.72 : 1.0;
}

- (void)tileTapped {
    [self.module handleTileTap];
}

@end

@implementation PCWModule
@synthesize contentModuleContext = _contentModuleContext;

- (instancetype)init {
    self = [super init];
    if (self) {
        gPCWModule = self;
        _tileController = [PCWTileController new];
        _tileController.module = self;
        notify_register_dispatch(kPCWIconChangedNotification, &gPCWIconToken, dispatch_get_main_queue(), ^(__unused int token) {
            if (!gPCWModule) return;
            [((PCWModule *)gPCWModule).tileController refreshGlyph];
            NSLog(@"[PicsewCC] tile glyph refreshed");
        });
    }
    return self;
}

- (UIViewController<CCUIContentModuleContentViewController> *)contentViewController {
    return self.tileController;
}

- (UIViewController *)backgroundViewController { return nil; }
- (CCUIContentModuleContext *)contentModuleContext { return _contentModuleContext; }
- (void)setContentModuleContext:(id)context { _contentModuleContext = context; }

- (void)handleTileTap {
    if (self.recordingActive) {
        self.recordingActive = NO;
        [self.tileController setRecordingActive:NO];
        PCWStopRecording();
        return;
    }
    if (self.startPending) {
        self.startPending = NO;
        self.startGeneration++;
        NSLog(@"[PicsewCC] delayed start cancelled");
        return;
    }
    self.startPending = YES;
    NSUInteger generation = ++self.startGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.startPending || generation != self.startGeneration) return;
        self.startPending = NO;
        PCWStartPicsewBroadcast();
    });
}

- (void)setTileActive:(BOOL)active {
    self.recordingActive = active;
    [self.tileController setRecordingActive:active];
}
@end