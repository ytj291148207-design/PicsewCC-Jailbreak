#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

static NSString * const kPCWPrefsPath = @"/var/mobile/Library/Preferences/com.minis.picsewcc.plist";
static NSString * const kPCWIconDirectory = @"/var/mobile/Library/Preferences/PicsewCC";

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

    UIButton *iconButton = [UIButton buttonWithType:UIButtonTypeSystem];
    iconButton.translatesAutoresizingMaskIntoConstraints = NO;
    [iconButton setTitle:@"用 Filza 打开图标素材目录" forState:UIControlStateNormal];
    iconButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    [iconButton addTarget:self action:@selector(openIconDirectory) forControlEvents:UIControlEventTouchUpInside];

    UILabel *iconHint = [UILabel new];
    iconHint.translatesAutoresizingMaskIntoConstraints = NO;
    iconHint.text = @"把透明的 Icon@3x.png / Icon@2x.png 放进该目录后 Respring，即可更换控制中心磁贴图标。";
    iconHint.textColor = UIColor.secondaryLabelColor;
    iconHint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    iconHint.numberOfLines = 0;

    [self.view addSubview:titleLabel];
    [self.view addSubview:self.valueLabel];
    [self.view addSubview:self.slider];
    [self.view addSubview:iconButton];
    [self.view addSubview:iconHint];
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [titleLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [titleLabel.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:28],
        [self.valueLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [self.valueLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:8],
        [self.slider.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [self.slider.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [self.slider.topAnchor constraintEqualToAnchor:self.valueLabel.bottomAnchor constant:16],
        [iconButton.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [iconButton.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [iconButton.topAnchor constraintEqualToAnchor:self.slider.bottomAnchor constant:24],
        [iconHint.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [iconHint.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [iconHint.topAnchor constraintEqualToAnchor:iconButton.bottomAnchor constant:6]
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

- (void)openIconDirectory {
    [[NSFileManager defaultManager] createDirectoryAtPath:kPCWIconDirectory withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *encoded = [kPCWIconDirectory stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    NSURL *url = encoded.length ? [NSURL URLWithString:[@"filza://view" stringByAppendingString:encoded]] : nil;
    UIApplication *application = [UIApplication sharedApplication];
    if (url && [application respondsToSelector:@selector(openURL:options:completionHandler:)]) {
        [application openURL:url options:@{} completionHandler:^(BOOL success) {
            if (success) return;
            dispatch_async(dispatch_get_main_queue(), ^{ [self showIconDirectoryAlert]; });
        }];
    } else {
        [self showIconDirectoryAlert];
    }
}

- (void)showIconDirectoryAlert {
    NSString *message = [NSString stringWithFormat:@"未打开 Filza。\n\n请通过 Filza/SSH 访问：\n%@\n\n替换 Icon@3x.png（推荐 144×144 透明 PNG）后 Respring。", kPCWIconDirectory];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"图标素材目录"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
