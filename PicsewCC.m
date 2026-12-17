#import <UIKit/UIKit.h>
#import <ReplayKit/ReplayKit.h>
#import <ControlCenterUIKit/CCUIContentModule-Protocol.h>
#import <ControlCenterUIKit/CCUIContentModuleContentViewController-Protocol.h>

// Minimal safety-first module:
// the visible control IS Apple's public ReplayKit picker. A physical user tap
// opens the system recording-provider sheet. No synthetic touch, global hook,
// private cross-process scan, or private stop API is used.

@interface PCWReplayKitContentViewController : UIViewController <CCUIContentModuleContentViewController>
@property(nonatomic, strong) RPSystemBroadcastPickerView *picker;
@property(nonatomic, strong) UILabel *instructionLabel;
@property(nonatomic) BOOL expanded;
@end

@implementation PCWReplayKitContentViewController

- (CGFloat)preferredExpandedContentHeight { return 112.0; }
- (CGFloat)preferredExpandedContentWidth { return 180.0; }
- (BOOL)providesOwnPlatter { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;

    self.picker = [[RPSystemBroadcastPickerView alloc] initWithFrame:CGRectZero];
    self.picker.translatesAutoresizingMaskIntoConstraints = NO;
    self.picker.showsMicrophoneButton = NO;
    [self.view addSubview:self.picker];

    self.instructionLabel = [UILabel new];
    self.instructionLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.instructionLabel.text = @"轻点录屏，选择 Picsew 并开始";
    self.instructionLabel.textAlignment = NSTextAlignmentCenter;
    self.instructionLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.instructionLabel.textColor = UIColor.whiteColor;
    self.instructionLabel.numberOfLines = 2;
    self.instructionLabel.hidden = YES;
    [self.view addSubview:self.instructionLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.picker.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.picker.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.picker.widthAnchor constraintEqualToConstant:64.0],
        [self.picker.heightAnchor constraintEqualToConstant:64.0],
        [self.instructionLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:8.0],
        [self.instructionLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8.0],
        [self.instructionLabel.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-8.0]
    ]];
}

- (void)willTransitionToExpandedContentMode:(BOOL)expanded {
    self.expanded = expanded;
    self.instructionLabel.hidden = !expanded;
}

- (void)didTransitionToExpandedContentMode:(BOOL)expanded {
    self.expanded = expanded;
    self.instructionLabel.hidden = !expanded;
}

@end

@interface PicsewCC : NSObject <CCUIContentModule>
@property(nonatomic, strong) PCWReplayKitContentViewController *contentController;
@end

@implementation PicsewCC

- (instancetype)init {
    self = [super init];
    if (self) _contentController = [PCWReplayKitContentViewController new];
    return self;
}

- (UIViewController<CCUIContentModuleContentViewController> *)contentViewController {
    return self.contentController;
}

- (UIViewController *)backgroundViewController {
    return nil;
}

@end
