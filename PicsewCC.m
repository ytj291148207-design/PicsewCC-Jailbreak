#import <UIKit/UIKit.h>
#import <ReplayKit/ReplayKit.h>
#import <ControlCenterUIKit/CCUIContentModule.h>
#import <ControlCenterUIKit/CCUIContentModuleContentViewController.h>
#import <ControlCenterUIKit/CCUIContentModuleContext.h>
#import <ControlCenterUIKit/CCUIToggleModule.h>
#import <ControlCenterUIKit/CCUIToggleViewController.h>
#import <CoreFoundation/CoreFoundation.h>

static NSString * const kPCWTouch = @"com.minis.picsewcc.touch";
static NSString * const kPCWStarted = @"com.minis.picsewcc.started";
static NSString * const kPCWStopped = @"com.minis.picsewcc.stopped";
static NSString * const kPCWSuite = @"com.minis.picsewcc";

@protocol PCWRPDaemonProtocol <NSObject>
- (void)stopSystemBroadcastWithHandler:(void (^)(NSError *error))handler;
@end

static void PCWStopBroadcast(void) {
    NSXPCConnection *c = [[NSXPCConnection alloc] initWithMachServiceName:@"com.apple.replayd" options:0];
    c.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(PCWRPDaemonProtocol)];
    [c resume];
    id<PCWRPDaemonProtocol> proxy = [c remoteObjectProxyWithErrorHandler:^(NSError *e) {
        NSLog(@"[PicsewCC] ReplayKit XPC error: %@", e);
        [c invalidate];
    }];
    [proxy stopSystemBroadcastWithHandler:^(NSError *e) {
        NSLog(@"[PicsewCC] stopSystemBroadcast: %@", e ?: @"OK");
        [c invalidate];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge CFStringRef)kPCWStopped, NULL, NULL, YES);
    }];
}

static NSTimer *gIdleTimer;
static void PCWRestartIdleTimer(void);
static void PCWHandleDarwin(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    NSString *n = (__bridge NSString *)name;
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([n isEqualToString:kPCWStarted]) PCWRestartIdleTimer();
        else if ([n isEqualToString:kPCWTouch] && gIdleTimer) PCWRestartIdleTimer();
        else if ([n isEqualToString:kPCWStopped]) { [gIdleTimer invalidate]; gIdleTimer = nil; }
    });
}
static void PCWRestartIdleTimer(void) {
    [gIdleTimer invalidate];
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kPCWSuite];
    NSTimeInterval seconds = [d doubleForKey:@"idleSeconds"];
    if (seconds < 1 || seconds > 120) seconds = 8;
    gIdleTimer = [NSTimer scheduledTimerWithTimeInterval:seconds repeats:NO block:^(__unused NSTimer *t) {
        gIdleTimer = nil;
        NSLog(@"[PicsewCC] no touch for %.1fs; requesting ReplayKit stop", seconds);
        PCWStopBroadcast();
    }];
}
static void PCWInstallIdleMonitor(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, PCWHandleDarwin, (__bridge CFStringRef)kPCWTouch, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, PCWHandleDarwin, (__bridge CFStringRef)kPCWStarted, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, PCWHandleDarwin, (__bridge CFStringRef)kPCWStopped, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    });
}

static NSString *PCWNodeText(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return ((UILabel *)v).text ?: @"";
    if ([v isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)v;
        return [NSString stringWithFormat:@"%@ %@", [b titleForState:UIControlStateNormal] ?: @"", b.accessibilityLabel ?: @""];
    }
    return v.accessibilityLabel ?: @"";
}
static UIView *PCWFindLabel(UIView *root, NSString *needle) {
    // Search deepest nodes first so a window/container accessibility summary
    // cannot be mistaken for the actual row or button.
    for (UIView *v in root.subviews) { UIView *r = PCWFindLabel(v, needle); if (r) return r; }
    if ([PCWNodeText(root).lowercaseString containsString:needle.lowercaseString]) return root;
    return nil;
}
static BOOL PCWActivate(UIView *v) {
    UIView *candidate = v;
    for (NSUInteger i = 0; i < 9 && candidate; i++, candidate = candidate.superview) {
        if ([candidate isKindOfClass:[UIControl class]]) {
            [(UIControl *)candidate sendActionsForControlEvents:UIControlEventTouchUpInside];
            return YES;
        }
        if ([candidate accessibilityActivate]) return YES;
    }
    return NO;
}
static void PCWCollectText(UIView *v, NSMutableString *out) {
    NSString *text = PCWNodeText(v);
    if (text.length) { [out appendString:text]; [out appendString:@" "]; }
    for (UIView *child in v.subviews) PCWCollectText(child, out);
}
static BOOL PCWWindowIsBroadcastPicker(UIWindow *w) {
    NSMutableString *text = [NSMutableString string];
    PCWCollectText(w, text);
    NSString *s = text.lowercaseString;
    return [s containsString:@"录屏"] || [s containsString:@"录制"] || [s containsString:@"直播"] ||
           [s containsString:@"screen recording"] || [s containsString:@"broadcast"] ||
           [s containsString:@"start recording"] || [s containsString:@"start broadcast"];
}
static NSArray<UIWindow *> *PCWAllWindows(void) {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        [windows addObjectsFromArray:((UIWindowScene *)scene).windows ?: @[]];
    }
    return windows;
}
static UIWindow *PCWKeyWindow(void) {
    for (UIWindow *window in PCWAllWindows()) if (window.isKeyWindow) return window;
    return nil;
}
static BOOL PCWScanWindows(NSString *needle, BOOL activate) {
    for (UIWindow *w in PCWAllWindows()) {
        // Avoid matching our own “Picsew 长截图” CC button.
        if (!PCWWindowIsBroadcastPicker(w)) continue;
        UIView *v = PCWFindLabel(w, needle);
        if (v) return activate ? PCWActivate(v) : YES;
    }
    return NO;
}

@interface PCWPickerAutomation : NSObject
@property(nonatomic, strong) RPSystemBroadcastPickerView *picker;
@property(nonatomic) BOOL didChoosePicsew;
@property(nonatomic) NSUInteger attempts;
+ (instancetype)shared;
- (void)start;
- (void)openPicker;
@end
@implementation PCWPickerAutomation
+ (instancetype)shared { static PCWPickerAutomation *x; static dispatch_once_t once; dispatch_once(&once, ^{ x = [PCWPickerAutomation new]; }); return x; }
- (void)start {
    PCWInstallIdleMonitor();
    self.didChoosePicsew = NO; self.attempts = 0;
    [self openPicker];
}
- (void)openPicker {
    UIWindow *window = PCWKeyWindow();
    if (!window) { NSLog(@"[PicsewCC] no key window"); return; }
    self.picker = [[RPSystemBroadcastPickerView alloc] initWithFrame:CGRectMake(0, 0, 44, 44)];
    self.picker.showsMicrophoneButton = NO;
    self.picker.alpha = 0.01;
    [window addSubview:self.picker]; [self.picker layoutIfNeeded];
    UIButton *button = nil;
    for (UIView *v in self.picker.subviews) if ([v isKindOfClass:[UIButton class]]) { button = (UIButton *)v; break; }
    if (!button) { NSLog(@"[PicsewCC] RPSystemBroadcastPickerView button missing"); [self.picker removeFromSuperview]; self.picker = nil; return; }
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    [self performSelector:@selector(scanPicker) withObject:nil afterDelay:0.35];
}
- (BOOL)activateStartButton {
    NSArray *labels = @[@"开始录制", @"开始直播", @"开始共享", @"Start Recording", @"Start Broadcast"];
    for (NSString *label in labels) if (PCWScanWindows(label, YES)) return YES;
    return NO;
}
- (void)scanPicker {
    if (++self.attempts > 40) { NSLog(@"[PicsewCC] picker automation timeout"); [self.picker removeFromSuperview]; self.picker = nil; return; }
    if (!self.didChoosePicsew) {
        if (PCWScanWindows(@"Picsew", YES)) {
            self.didChoosePicsew = YES;
            NSLog(@"[PicsewCC] selected Picsew row; waiting for confirmation");
        }
    } else if ([self activateStartButton]) {
        NSLog(@"[PicsewCC] activated Start Recording; starting inactivity timer immediately");
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge CFStringRef)kPCWStarted, NULL, NULL, YES);
        [self.picker removeFromSuperview]; self.picker = nil; return;
    }
    [self performSelector:@selector(scanPicker) withObject:nil afterDelay:0.35];
}
@end

@interface PCWSettingsViewController : CCUIToggleViewController <CCUIContentModuleContentViewController>
@property(nonatomic, strong) UISlider *idleSlider;
@property(nonatomic, strong) UILabel *idleLabel;
@end

@interface PicsewCC : CCUIToggleModule { BOOL _selected; }
@end
@implementation PicsewCC
- (UIImage *)iconGlyph { return [UIImage systemImageNamed:@"record.circle"]; }
- (UIImage *)selectedIconGlyph { return [UIImage systemImageNamed:@"record.circle.fill"]; }
- (UIColor *)selectedColor { return UIColor.systemRedColor; }
- (BOOL)isSelected { return _selected; }
- (UIViewController<CCUIContentModuleContentViewController> *)contentViewController {
    static PCWSettingsViewController *vc;
    static dispatch_once_t once; dispatch_once(&once, ^{ vc = [PCWSettingsViewController new]; });
    vc.module = self;
    return vc;
}
- (void)setSelected:(BOOL)value {
    _selected = value;
    [super refreshState];
    if (value) {
        PCWInstallIdleMonitor();
        dispatch_async(dispatch_get_main_queue(), ^{ [[PCWPickerAutomation shared] start]; });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ self->_selected = NO; [self refreshState]; });
    }
}
@end

@implementation PCWSettingsViewController
- (CGFloat)preferredExpandedContentHeight { return 88.0; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    self.idleLabel = [UILabel new]; self.idleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.idleLabel.textColor = UIColor.whiteColor; self.idleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.idleSlider = [UISlider new]; self.idleSlider.translatesAutoresizingMaskIntoConstraints = NO;
    self.idleSlider.minimumValue = 1; self.idleSlider.maximumValue = 120; self.idleSlider.hidden = YES; self.idleLabel.hidden = YES;
    [self.idleSlider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.idleLabel]; [self.view addSubview:self.idleSlider];
    [NSLayoutConstraint activateConstraints:@[
        [self.idleLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.idleLabel.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:16],
        [self.idleSlider.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.idleSlider.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.idleSlider.topAnchor constraintEqualToAnchor:self.idleLabel.bottomAnchor constant:4]
    ]];
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kPCWSuite];
    float seconds = [d floatForKey:@"idleSeconds"]; if (seconds < 1 || seconds > 120) seconds = 8;
    self.idleSlider.value = seconds; [self updateLabel:seconds];
}
- (void)sliderChanged:(UISlider *)s {
    float sec = roundf(s.value); s.value = sec; [self updateLabel:sec];
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kPCWSuite]; [d setFloat:sec forKey:@"idleSeconds"]; [d synchronize];
}
- (void)updateLabel:(float)s { self.idleLabel.text = [NSString stringWithFormat:@"无触摸自动停止：%.0f 秒", s]; }
- (void)willTransitionToExpandedContentMode:(BOOL)expanded {
    [super willTransitionToExpandedContentMode:expanded];
    self.idleSlider.hidden = !expanded; self.idleLabel.hidden = !expanded;
}
@end
