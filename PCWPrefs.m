#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <string.h>

static NSString * const kPCWPrefsPath = @"/var/mobile/Library/Preferences/com.minis.picsewcc.plist";
static NSString * const kPCWLegacyIconDirectory = @"/var/mobile/Library/Preferences/PicsewCC";

static NSMutableDictionary *PCWReadPrefs(void) {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kPCWPrefsPath];
    return dict ? [dict mutableCopy] : [NSMutableDictionary dictionary];
}

static void PCWWritePrefs(NSMutableDictionary *dict) {
    if (![dict writeToFile:kPCWPrefsPath atomically:YES]) {
        NSLog(@"[PicsewCC] failed to write settings to %@", kPCWPrefsPath);
    }
}

static float PCWReadIdleSeconds(void) {
    NSNumber *value = PCWReadPrefs()[@"idleSeconds"];
    float seconds = [value isKindOfClass:[NSNumber class]] ? value.floatValue : 8.0f;
    if (seconds < 1.0f || seconds > 120.0f) seconds = 8.0f;
    return seconds;
}

static float PCWReadIconSize(void) {
    NSNumber *value = PCWReadPrefs()[@"iconSize"];
    float size = [value isKindOfClass:[NSNumber class]] ? value.floatValue : 24.0f;
    if (size < 8.0f || size > 48.0f) size = 24.0f;
    return size;
}

static NSString *PCWCurrentDylibPath(void) {
    Dl_info info;
    memset(&info, 0, sizeof(info));
    if (dladdr((const void *)&PCWCurrentDylibPath, &info) == 0 || !info.dli_fname) return nil;
    return [NSString stringWithUTF8String:info.dli_fname];
}

static NSString *PCWResolveModuleBundlePath(void) {
    // If Preferences happens to have the module class, use its bundle directly.
    Class moduleClass = NSClassFromString(@"PicsewCC");
    if (moduleClass) {
        NSString *path = [NSBundle bundleForClass:moduleClass].bundlePath;
        if (path.length) return path;
    }

    // roothide: dylib path is under a dynamic .jbroot-XXXX; strip back to its root.
    NSString *dylib = PCWCurrentDylibPath();
    NSRange jbrootRange = dylib ? [dylib rangeOfString:@".jbroot-"] : NSMakeRange(NSNotFound, 0);
    if (jbrootRange.location != NSNotFound) {
        NSString *root = [dylib substringToIndex:jbrootRange.location];
        NSString *candidate = [root stringByAppendingString:@"/Library/ControlCenter/Bundles/PicsewCC.bundle"];
        if ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) return candidate;
    }

    // roothide: scan dynamic .jbroot-XXXX directories under SpringBoard application storage.
    NSArray<NSString *> *parents = @[ @"/var/containers/Bundle/Application", @"/private/var/containers/Bundle/Application" ];
    for (NSString *parent in parents) {
        NSArray<NSString *> *entries = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:parent error:nil];
        for (NSString *entry in [entries sortedArrayUsingSelector:@selector(compare:)]) {
            if (![entry hasPrefix:@".jbroot-"]) continue;
            NSString *candidate = [[[parent stringByAppendingPathComponent:entry]
                                    stringByAppendingString:@"/Library/ControlCenter/Bundles/PicsewCC.bundle"] copy];
            if ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) return candidate;
        }
    }

    // rootless / rootful fallbacks.
    NSArray<NSString *> *fallbacks = @[
        @"/var/jb/Library/ControlCenter/Bundles/PicsewCC.bundle",
        @"/Library/ControlCenter/Bundles/PicsewCC.bundle"
    ];
    for (NSString *candidate in fallbacks) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) return candidate;
    }
    return nil;
}

static NSString *PCWResolveIconDirectory(void) {
    NSString *bundle = PCWResolveModuleBundlePath();
    if (bundle.length) return [bundle stringByAppendingPathComponent:@"CustomIcons"];
    // Only fallback where the module also looks for legacy custom icons.
    return kPCWLegacyIconDirectory;
}

@interface PCWSettingsController : UIViewController
@property(nonatomic, strong) UILabel *valueLabel;
@property(nonatomic, strong) UISlider *slider;
@property(nonatomic, strong) UILabel *iconSizeLabel;
@property(nonatomic, strong) UISlider *iconSizeSlider;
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

    UILabel *iconTitleLabel = [UILabel new];
    iconTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    iconTitleLabel.text = @"磁贴图标大小";
    iconTitleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];

    self.iconSizeLabel = [UILabel new];
    self.iconSizeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.iconSizeLabel.textColor = UIColor.secondaryLabelColor;
    self.iconSizeLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];

    self.iconSizeSlider = [UISlider new];
    self.iconSizeSlider.translatesAutoresizingMaskIntoConstraints = NO;
    self.iconSizeSlider.minimumValue = 8.0f;
    self.iconSizeSlider.maximumValue = 48.0f;
    self.iconSizeSlider.continuous = NO;
    [self.iconSizeSlider addTarget:self action:@selector(iconSizeChanged:) forControlEvents:UIControlEventValueChanged];

    UIButton *iconButton = [UIButton buttonWithType:UIButtonTypeSystem];
    iconButton.translatesAutoresizingMaskIntoConstraints = NO;
    [iconButton setTitle:@"用 Filza 打开图标素材目录" forState:UIControlStateNormal];
    iconButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    [iconButton addTarget:self action:@selector(openIconDirectory) forControlEvents:UIControlEventTouchUpInside];

    UILabel *iconHint = [UILabel new];
    iconHint.translatesAutoresizingMaskIntoConstraints = NO;
    iconHint.text = @"把透明的 Icon@3x.png（144×144）或 Icon@2x.png（96×96）放进该目录后 Respring。";
    iconHint.textColor = UIColor.secondaryLabelColor;
    iconHint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    iconHint.numberOfLines = 0;

    [self.view addSubview:titleLabel];
    [self.view addSubview:self.valueLabel];
    [self.view addSubview:self.slider];
    [self.view addSubview:iconTitleLabel];
    [self.view addSubview:self.iconSizeLabel];
    [self.view addSubview:self.iconSizeSlider];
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
        [iconTitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [iconTitleLabel.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [iconTitleLabel.topAnchor constraintEqualToAnchor:self.slider.bottomAnchor constant:28],
        [self.iconSizeLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [self.iconSizeLabel.topAnchor constraintEqualToAnchor:iconTitleLabel.bottomAnchor constant:8],
        [self.iconSizeSlider.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [self.iconSizeSlider.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [self.iconSizeSlider.topAnchor constraintEqualToAnchor:self.iconSizeLabel.bottomAnchor constant:10],
        [iconButton.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [iconButton.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [iconButton.topAnchor constraintEqualToAnchor:self.iconSizeSlider.bottomAnchor constant:24],
        [iconHint.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [iconHint.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [iconHint.topAnchor constraintEqualToAnchor:iconButton.bottomAnchor constant:6]
    ]];

    float seconds = PCWReadIdleSeconds();
    self.slider.value = seconds;
    [self updateLabel:seconds];
    float iconSize = PCWReadIconSize();
    self.iconSizeSlider.value = iconSize;
    [self updateIconSizeLabel:iconSize];
}

- (void)sliderChanged:(UISlider *)slider {
    float seconds = roundf(slider.value);
    slider.value = seconds;
    NSMutableDictionary *dict = PCWReadPrefs();
    dict[@"idleSeconds"] = @(seconds);
    PCWWritePrefs(dict);
    [self updateLabel:seconds];
}

- (void)iconSizeChanged:(UISlider *)slider {
    float size = roundf(slider.value);
    slider.value = size;
    NSMutableDictionary *dict = PCWReadPrefs();
    dict[@"iconSize"] = @(size);
    PCWWritePrefs(dict);
    [self updateIconSizeLabel:size];
}

- (void)updateLabel:(float)seconds {
    self.valueLabel.text = [NSString stringWithFormat:@"当前：%.0f 秒没有触摸后停止录制", seconds];
}

- (void)updateIconSizeLabel:(float)size {
    self.iconSizeLabel.text = [NSString stringWithFormat:@"当前：%.0f pt（修改后 Respring 生效）", size];
}

- (void)openIconDirectory {
    NSString *directory = PCWResolveIconDirectory();
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *encoded = [directory stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    NSURL *url = encoded.length ? [NSURL URLWithString:[@"filza://view" stringByAppendingString:encoded]] : nil;
    UIApplication *application = [UIApplication sharedApplication];
    if (url && [application respondsToSelector:@selector(openURL:options:completionHandler:)]) {
        [application openURL:url options:@{} completionHandler:^(BOOL success) {
            if (success) return;
            dispatch_async(dispatch_get_main_queue(), ^{ [self showIconDirectoryAlert:directory]; });
        }];
    } else {
        [self showIconDirectoryAlert:directory];
    }
}

- (void)showIconDirectoryAlert:(NSString *)directory {
    NSString *message = [NSString stringWithFormat:@"未打开 Filza。\n\n请通过 Filza/SSH 访问：\n%@\n\n替换 Icon@3x.png（推荐 144×144 透明 PNG）后 Respring。", directory];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"图标素材目录"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end