#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

static NSString * const kPCWPrefsPath = @"/var/mobile/Library/Preferences/com.minis.picsewcc.plist";

static float PCWReadIdleSeconds(void) {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kPCWPrefsPath];
    NSNumber *value = [dict[@"idleSeconds"] isKindOfClass:[NSNumber class]] ? dict[@"idleSeconds"] : nil;
    float seconds = value ? value.floatValue : 8.0f;
    if (seconds < 1.0f || seconds > 120.0f) seconds = 8.0f;
    return seconds;
}

static void PCWWriteIdleSeconds(float seconds) {
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:kPCWPrefsPath] ?: [NSMutableDictionary dictionary];
    dict[@"idleSeconds"] = @(seconds);
    if (![dict writeToFile:kPCWPrefsPath atomically:YES]) {
        NSLog(@"[PicsewCC] failed to write settings to %@", kPCWPrefsPath);
    }
}

@interface PCWSettingsController : UIViewController
@property(nonatomic, strong) UILabel *valueLabel;
@property(nonatomic, strong) UISlider *slider;
@end

@implementation PCWSettingsController
- (void)setSpecifier:(id)specifier {}
- (void)setParentController:(id)parentController {}
- (void)setRootController:(id)rootController {}
- (void)setPreferenceValue:(id)value specifier:(id)specifier {}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Picsew 长截图";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;

    UILabel *titleLabel = [UILabel new];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.text = @"无触摸自动停止录屏";
    titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];

    self.valueLabel = [UILabel new];
    self.valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.valueLabel.textColor = UIColor.secondaryLabelColor;
    self.valueLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];

    self.slider = [UISlider new];
    self.slider.translatesAutoresizingMaskIntoConstraints = NO;
    self.slider.minimumValue = 1.0f;
    self.slider.maximumValue = 120.0f;
    self.slider.continuous = NO;
    [self.slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];

    [self.view addSubview:titleLabel];
    [self.view addSubview:self.valueLabel];
    [self.view addSubview:self.slider];
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [titleLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [titleLabel.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:28],
        [self.valueLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [self.valueLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:8],
        [self.slider.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [self.slider.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [self.slider.topAnchor constraintEqualToAnchor:self.valueLabel.bottomAnchor constant:16]
    ]];

    float seconds = PCWReadIdleSeconds();
    self.slider.value = seconds;
    [self updateLabel:seconds];
}

- (void)sliderChanged:(UISlider *)slider {
    float seconds = roundf(slider.value);
    slider.value = seconds;
    PCWWriteIdleSeconds(seconds);
    [self updateLabel:seconds];
}

- (void)updateLabel:(float)seconds {
    self.valueLabel.text = [NSString stringWithFormat:@"当前：%.0f 秒没有触摸后停止录制", seconds];
}
@end
