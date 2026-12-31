#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import "USDHeaderView.h"
#import "USDSettings.h"

static const CGFloat kCredit = 96;

// Symbol and tile color for each row that has an icon.
static NSDictionary<NSString *, NSArray *> *rowIcons(void) {
    return @{
        @"enabled": @[@"power", UIColor.systemGreenColor],
        @"wordSnap": @[@"text.word.spacing", UIColor.systemBlueColor],
        @"undo": @[@"arrow.uturn.backward", UIColor.systemOrangeColor],
        @"sentences": @[@"text.quote", UIColor.systemIndigoColor],
        @"crumble": @[@"sparkles", UIColor.systemPurpleColor],
        @"combo": @[@"bolt.fill", UIColor.systemYellowColor],
        @"boss": @[@"heart.fill", UIColor.systemRedColor],
        @"drawer": @[@"tray.full.fill", UIColor.systemRedColor],
        @"sounds": @[@"speaker.wave.2.fill", UIColor.systemTealColor],
        @"haptics": @[@"waveform", UIColor.systemPinkColor],
    };
}

static UIImage *iconTile(NSString *symbol, UIColor *color) {
    CGRect r = CGRectMake(0, 0, 29, 29);
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    UIImage *glyph = [[UIImage systemImageNamed:symbol withConfiguration:config] imageWithTintColor:UIColor.whiteColor
        renderingMode:UIImageRenderingModeAlwaysOriginal];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:r.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [color setFill];
        [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:7] fill];
        CGSize s = glyph.size;
        [glyph drawAtPoint:CGPointMake((r.size.width - s.width) / 2, (r.size.height - s.height) / 2)];
    }];
}

@interface USDRootListController : PSListController
@end

@implementation USDRootListController {
    USDHeaderView *_header;
    USDCreditView *_credit;
}

- (UITableViewStyle)tableViewStyle {
    return UITableViewStyleInsetGrouped;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    _header = [[USDHeaderView alloc] initWithFrame:CGRectMake(0, 0, 320, USDHeaderHeight())];
    _credit = [[USDCreditView alloc] initWithFrame:CGRectMake(0, 0, 320, kCredit)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(tint) name:USDSettingsChanged object:nil];
    [self tint];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // A table only notices a header's new width when the header is set again.
    CGFloat width = self.table.bounds.size.width;
    CGSize header = CGSizeMake(width, USDHeaderHeight());
    if (self.table.tableHeaderView != _header || !CGSizeEqualToSize(_header.frame.size, header)) {
        _header.frame = CGRectMake(0, 0, header.width, header.height);
        self.table.tableHeaderView = _header;
    }
    if (self.table.tableFooterView != _credit || _credit.frame.size.width != width) {
        _credit.frame = CGRectMake(0, 0, width, kCredit);
        self.table.tableFooterView = _credit;
    }
}

// The page takes on the color chosen for the ruler.
- (void)tint {
    self.view.tintColor = USDAccent();
    [self.view setNeedsLayout]; // the card grows for a pet
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
        NSDictionary *icons = rowIcons();
        for (PSSpecifier *s in _specifiers) {
            NSArray *icon = icons[[s propertyForKey:@"key"] ?: @""];
            if (icon) [s setProperty:iconTile(icon[0], icon[1]) forKey:@"iconImage"];
        }
    }
    return _specifiers;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    id value = key ? CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR(USD_DOMAIN))) : nil;
    return value ?: [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key) USDSave(key, value);
    USDPrefs prefs = USDStoredPrefs();
    if ([key isEqualToString:@"sounds"]) USDPlayRemoved(prefs, USDPickEffect(prefs.effect)); // hear it straight away
}

- (void)ask:(NSString *)title message:(NSString *)message thenClear:(NSArray<NSString *> *)keys {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        for (NSString *key in keys) USDSave(key, nil);
        [self reloadSpecifiers];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetSettings {
    [self ask:@"Reset Settings?" message:@"Every setting goes back to how it was at first. Your stats stay."
        thenClear:@[@"enabled", @"style", @"color", @"customColor", @"sensitivity", @"wordSnap", @"undo", @"haptics",
                    @"sentences", @"crumble", @"effect", @"sounds", @"combo", @"drawer", @"pack", @"theme", @"pet", @"boss"]];
}

- (void)resetStats {
    [self ask:@"Reset Stats?" message:@"Letters, words and swipes go back to zero. This cannot be undone."
        thenClear:@[@"totalLetters", @"totalWords", @"totalSwipes"]];
}

@end
