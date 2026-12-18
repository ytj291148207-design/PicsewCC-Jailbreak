#import <UIKit/UIKit.h>
#import <ControlCenterUIKit/CCUIToggleModule.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <notify.h>
#import <string.h>
#import <stdlib.h>

@protocol PCWRPDaemonProtocol <NSObject>
- (void)stopSystemBroadcastWithHandler:(void (^)(NSError *error))handler;
@end

static const char kPCWTouchNotification[] = "com.minis.picsewcc.touch";
static NSString * const kPCWSettingsPath = @"/var/mobile/Library/Preferences/com.minis.picsewcc.plist";

static id gPCWModule = nil;
static id gPCWPicker = nil;
static BOOL gPCWRecordingActive = NO;
static BOOL gPCWAutoFlowRunning = NO;
static BOOL gPCWPickedPicsew = NO;
static BOOL gPCWSuppressSelection = NO;
static NSUInteger gPCWScanAttempts = 0;
static NSTimer *gPCWIdleTimer = nil;
static int gPCWTouchToken = -1;
static NSXPCConnection *gPCWStopConnection = nil;

#pragma mark - Settings

static NSTimeInterval PCWConfiguredSeconds(void) {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kPCWSettingsPath];
    NSNumber *value = [dict[@"idleSeconds"] isKindOfClass:[NSNumber class]] ? dict[@"idleSeconds"] : nil;
    NSTimeInterval seconds = value ? value.doubleValue : 8.0;
    if (seconds < 1.0 || seconds > 120.0) seconds = 8.0;
    return seconds;
}

#pragma mark - Window / label scanning

static NSArray<UIWindow *> *PCWAllWindows(void) {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        [windows addObjectsFromArray:((UIWindowScene *)scene).windows ?: @[]];
    }
    return windows;
}

static UIWindow *PCWActiveWindow(void) {
    NSArray<UIWindow *> *windows = PCWAllWindows();
    for (UIWindow *window in windows) {
        if (window.isKeyWindow && !window.hidden) return window;
    }
    for (UIWindow *window in windows) {
        if (!window.hidden && window.alpha > 0.0 && window.windowLevel == UIWindowLevelNormal) return window;
    }
    return nil;
}

static NSString *PCWNodeText(UIView *view) {
    if ([view isKindOfClass:[UILabel class]]) return ((UILabel *)view).text ?: @"";
    if ([view isKindOfClass:[UIButton class]]) {
        UIButton *button = (UIButton *)view;
        return [NSString stringWithFormat:@"%@ %@",
                [button titleForState:UIControlStateNormal] ?: @"",
                button.accessibilityLabel ?: @""];
    }
    return view.accessibilityLabel ?: @"";
}

static void PCWCollectText(UIView *view, NSMutableString *output) {
    NSString *text = PCWNodeText(view);
    if (text.length) {
        [output appendString:text];
        [output appendString:@" "];
    }
    for (UIView *child in view.subviews) PCWCollectText(child, output);
}

static BOOL PCWWindowHasStartButton(UIWindow *window) {
    NSMutableString *text = [NSMutableString string];
    PCWCollectText(window, text);
    NSString *lower = text.lowercaseString;
    return [lower containsString:@"开始录制"] || [lower containsString:@"开始直播"] ||
           [lower containsString:@"开始共享"] || [lower containsString:@"start recording"] ||
           [lower containsString:@"start broadcast"];
}

static UIView *PCWFindLabel(UIView *root, NSString *needle) {
    for (UIView *child in root.subviews) {
        UIView *found = PCWFindLabel(child, needle);
        if (found) return found;
    }
    if ([PCWNodeText(root).lowercaseString containsString:needle.lowercaseString]) return root;
    return nil;
}

static BOOL PCWActivateView(UIView *view) {
    UIView *candidate = view;
    for (NSUInteger i = 0; i < 9 && candidate; i++, candidate = candidate.superview) {
        if ([candidate isKindOfClass:[UIControl class]]) {
            [(UIControl *)candidate sendActionsForControlEvents:UIControlEventTouchUpInside];
            return YES;
        }
        if ([candidate accessibilityActivate]) return YES;
    }
    return NO;
}

static BOOL PCWScanPickerWindow(NSString *needle, BOOL activate) {
    for (UIWindow *window in PCWAllWindows()) {
        // Only the broadcast sheet has a Start Recording/Start Broadcast action.
        // This avoids matching the PicsewCC label inside Control Center itself.
        if (!PCWWindowHasStartButton(window)) continue;
        UIView *match = PCWFindLabel(window, needle);
        if (match) return activate ? PCWActivateView(match) : YES;
    }
    return NO;
}

static BOOL PCWActivateStartButton(void) {
    NSArray<NSString *> *labels = @[@"开始录制", @"开始直播", @"开始共享", @"Start Recording", @"Start Broadcast"];
    for (NSString *label in labels) {
        if (PCWScanPickerWindow(label, YES)) return YES;
    }
    return NO;
}

#pragma mark - Idle timer and stop

static void PCWFinishRecording(void) {
    gPCWRecordingActive = NO;
    [gPCWIdleTimer invalidate];
    gPCWIdleTimer = nil;
    gPCWSuppressSelection = YES;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(gPCWModule, @selector(setSelected:), NO);
    gPCWSuppressSelection = NO;
    NSLog(@"[PicsewCC] recording state cleared");
}

static Class PCWFindDaemonClass(void) {
    Class candidate = NSClassFromString(@"RPDaemonProxy");
    SEL stopSelector = @selector(stopSystemBroadcastWithHandler:);
    if (candidate && class_getInstanceMethod(candidate, stopSelector)) return candidate;

    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return Nil;
    Class *classes = (Class *)malloc(sizeof(Class) * (NSUInteger)count);
    if (!classes) return Nil;
    count = objc_getClassList(classes, count);
    Class found = Nil;
    for (int i = 0; i < count; i++) {
        if (!class_getInstanceMethod(classes[i], stopSelector)) continue;
        const char *name = class_getName(classes[i]);
        if (name && (strstr(name, "RPDaemon") || strstr(name, "ReplayKit"))) {
            found = classes[i];
            break;
        }
    }
    free(classes);
    return found;
}

static void PCWStopSystemBroadcast(void) {
    __block BOOL completed = NO;
    __block BOOL invoked = NO;
    void (^done)(NSError *) = ^(NSError *error) {
        if (completed) return;
        completed = YES;
        NSLog(@"[PicsewCC] stop system broadcast result: %@", error ?: @"OK");
        dispatch_async(dispatch_get_main_queue(), ^{
            PCWFinishRecording();
        });
    };

    Class daemonClass = PCWFindDaemonClass();
    if (daemonClass) {
        id daemon = nil;
        SEL sharedSel = @selector(sharedInstance);
        if (class_respondsToSelector(object_getClass(daemonClass), sharedSel)) {
            daemon = ((id (*)(id, SEL))objc_msgSend)(daemonClass, sharedSel);
        }
        if (!daemon) {
            id allocated = ((id (*)(id, SEL))objc_msgSend)(daemonClass, @selector(alloc));
            if (allocated) daemon = ((id (*)(id, SEL))objc_msgSend)(allocated, @selector(init));
        }
        if (daemon && [daemon respondsToSelector:@selector(stopSystemBroadcastWithHandler:)]) {
            invoked = YES;
            NSLog(@"[PicsewCC] stopping via %s", class_getName(daemonClass));
            [(id<PCWRPDaemonProtocol>)daemon stopSystemBroadcastWithHandler:^(NSError *error) {
                done(error);
            }];
        }
    }

    if (!invoked) {
        NSXPCConnection *connection = [[NSXPCConnection alloc] initWithMachServiceName:@"com.apple.replayd" options:0];
        gPCWStopConnection = connection;
        connection.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(PCWRPDaemonProtocol)];
        [connection resume];
        id<PCWRPDaemonProtocol> proxy = [connection remoteObjectProxyWithErrorHandler:^(NSError *error) {
            NSLog(@"[PicsewCC] replayd XPC error: %@", error);
            done(error);
        }];
        [proxy stopSystemBroadcastWithHandler:^(NSError *error) {
            done(error);
        }];
    }

    // Never leave the UI/timer stuck if a private service does not reply.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!completed) {
            done(nil);
            [gPCWStopConnection invalidate];
            gPCWStopConnection = nil;
        }
    });
}

static void PCWRestartIdleTimer(void) {
    if (!gPCWRecordingActive) return;
    [gPCWIdleTimer invalidate];
    NSTimeInterval seconds = PCWConfiguredSeconds();
    gPCWIdleTimer = [NSTimer scheduledTimerWithTimeInterval:seconds repeats:NO block:^(__unused NSTimer *timer) {
        gPCWIdleTimer = nil;
        if (!gPCWRecordingActive) return;
        NSLog(@"[PicsewCC] no touch for %.1f seconds; stopping recording", seconds);
        PCWStopSystemBroadcast();
    }];
}

static void PCWInstallTouchMonitor(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        int status = notify_register_dispatch(kPCWTouchNotification, &gPCWTouchToken, dispatch_get_main_queue(), ^(int token) {
            if (gPCWRecordingActive && gPCWIdleTimer) PCWRestartIdleTimer();
        });
        if (status != NOTIFY_STATUS_OK) NSLog(@"[PicsewCC] touch notify registration failed: %d", status);
    });
}

static void PCWBeginRecording(void) {
    if (gPCWRecordingActive) return;
    gPCWRecordingActive = YES;
    gPCWAutoFlowRunning = NO;
    PCWInstallTouchMonitor();
    gPCWSuppressSelection = YES;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(gPCWModule, @selector(setSelected:), YES);
    gPCWSuppressSelection = NO;
    PCWRestartIdleTimer();
    NSLog(@"[PicsewCC] recording started; idle timeout %.0fs", PCWConfiguredSeconds());
}

#pragma mark - Picker automation

static void PCWRemovePicker(void) {
    if ([gPCWPicker respondsToSelector:@selector(removeFromSuperview)]) {
        [(UIView *)gPCWPicker removeFromSuperview];
    }
    gPCWPicker = nil;
}

static void PCWScanPicker(void) {
    if (!gPCWAutoFlowRunning) {
        PCWRemovePicker();
        return;
    }
    if (++gPCWScanAttempts > 60) {
        NSLog(@"[PicsewCC] picker automation timed out");
        gPCWAutoFlowRunning = NO;
        PCWRemovePicker();
        return;
    }

    if (!gPCWPickedPicsew) {
        if (PCWScanPickerWindow(@"Picsew", YES)) {
            gPCWPickedPicsew = YES;
            NSLog(@"[PicsewCC] selected Picsew row");
        }
    } else if (PCWActivateStartButton()) {
        NSLog(@"[PicsewCC] tapped Start Recording");
        PCWRemovePicker();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            PCWBeginRecording();
        });
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PCWScanPicker();
    });
}

static void PCWOpenStandardPicker(void) {
    UIWindow *window = PCWActiveWindow();
    if (!window) {
        NSLog(@"[PicsewCC] no active window for ReplayKit picker");
        gPCWAutoFlowRunning = NO;
        return;
    }
    Class pickerClass = NSClassFromString(@"RPSystemBroadcastPickerView");
    if (!pickerClass) {
        NSLog(@"[PicsewCC] ReplayKit picker class unavailable");
        gPCWAutoFlowRunning = NO;
        return;
    }

    UIView *picker = [[pickerClass alloc] initWithFrame:CGRectMake(-96.0, -96.0, 48.0, 48.0)];
    gPCWPicker = picker;
    if ([picker respondsToSelector:@selector(setShowsMicrophoneButton:)]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(picker, @selector(setShowsMicrophoneButton:), NO);
    }
    picker.alpha = 0.02;
    [window addSubview:picker];
    [picker layoutIfNeeded];

    UIButton *button = nil;
    for (UIView *view in picker.subviews) {
        if ([view isKindOfClass:[UIButton class]]) {
            button = (UIButton *)view;
            break;
        }
    }
    if (!button) {
        NSLog(@"[PicsewCC] picker control unavailable");
        PCWRemovePicker();
        gPCWAutoFlowRunning = NO;
        return;
    }

    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PCWScanPicker();
    });
}

#pragma mark - Module

@interface PicsewCC : CCUIToggleModule {
    BOOL _selected;
}
@end

@implementation PicsewCC

- (instancetype)init {
    self = [super init];
    if (self) gPCWModule = self;
    return self;
}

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
    if (gPCWSuppressSelection || !selected) return;
    if (gPCWRecordingActive || gPCWAutoFlowRunning) return;

    gPCWAutoFlowRunning = YES;
    gPCWPickedPicsew = NO;
    gPCWScanAttempts = 0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PCWOpenStandardPicker();
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gPCWRecordingActive) return;
        gPCWSuppressSelection = YES;
        _selected = NO;
        ((void (*)(id, SEL))objc_msgSend)(self, @selector(refreshState));
        gPCWSuppressSelection = NO;
    });
}
@end
