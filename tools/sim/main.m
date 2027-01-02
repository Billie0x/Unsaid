// A small app for the simulator. "test" checks TextEngine against real text fields;
// anything else opens the real settings page for a screenshot.
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "../../Boss.h"
#import "../../Crumble.h"
#import "../../Pet.h"
#import "../../RulerView.h"
#import "../../Scrubber.h"
#import "../../Sounds.h"
#import "../../TextEngine.h"

static int failures;

static void check(NSString *what, NSString *got, NSString *want) {
    BOOL ok = [got isEqualToString:want];
    failures += !ok;
    printf("%s %s: \"%s\"%s\n", ok ? "PASS" : "FAIL", what.UTF8String, got.UTF8String,
           ok ? "" : [NSString stringWithFormat:@" expected \"%@\"", want].UTF8String);
}

static void drag(uint16_t session, USDPhase phase, uint16_t count, USDSnap snap) {
    [USDTextEngine.shared handle:(USDMessage){session, phase, snap, count}];
}

static void save(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, CFSTR(USD_DOMAIN));
}

static void put(UITextView *view, NSString *text, NSUInteger cursor) {
    view.text = text;
    view.selectedRange = NSMakeRange(cursor, 0);
}

// Taps every button with this label that can be tapped, and says how many there were.
static int tap(UIView *view, NSString *label) {
    if (!view.userInteractionEnabled) return 0;
    int hits = 0;
    if ([view isKindOfClass:UIButton.class] && [view.accessibilityLabel isEqualToString:label]) {
        [(UIButton *)view sendActionsForControlEvents:UIControlEventTouchUpInside];
        hits++;
    }
    for (UIView *child in [view.subviews copy]) hits += tap(child, label);
    return hits;
}

static UIView *findView(UIView *view, NSString *identifier) {
    if ([view.accessibilityIdentifier isEqualToString:identifier]) return view;
    for (UIView *child in view.subviews) {
        UIView *found = findView(child, identifier);
        if (found) return found;
    }
    return nil;
}

// Ten rulers over rows of fake keys, placed the way the keyboard does it. With pets: one ruler for each.
static UIView *rulersOverKeys(CGFloat width, CGFloat corner, UIColor *keyColor, NSInteger first, BOOL pets) {
    NSInteger rows = pets ? USDPetCount - 1 : 10;
    CGFloat step = pets ? 110 : 56;
    UIView *board = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, step * rows + 14)];
    for (NSInteger i = 0; i < rows; i++) {
        CGFloat y = step - 42 + i * step;
        CGRect backspace = CGRectMake(width - 3 - 42, y, 42, 42);
        NSMutableArray *keys = [@[[NSValue valueWithCGRect:CGRectMake(3, y, 42, 42)], [NSValue valueWithCGRect:backspace]] mutableCopy];
        CGFloat step = (width - 110) / 7;
        for (NSInteger k = 0; k < 7; k++) [keys addObject:[NSValue valueWithCGRect:CGRectMake(58 + k * step, y, step - 6, 42)]];
        for (NSValue *key in keys) {
            UIView *v = [[UIView alloc] initWithFrame:key.CGRectValue];
            v.backgroundColor = keyColor;
            v.layer.cornerRadius = corner;
            [board addSubview:v];
        }
        USDPrefs prefs = USDDefaultPrefs();
        prefs.theme = pets ? USDThemeClassic : (USDTheme)(first + i);
        prefs.pet = pets ? (USDPet)(i + 1) : USDPetNone;
        CGRect grown = CGRectInset(backspace, -USDKeyOverlap, -USDKeyOverlap);
        USDRulerView *ruler = [[USDRulerView alloc] initWithFrame:USDRulerFrame(grown, width) thumbSize:grown.size prefs:prefs];
        ruler.thumbX = width * 0.55;
        [ruler showCount:16];
        [board addSubview:ruler];
    }
    return board;
}

// Bright green keys must not show anywhere around a ruler.
static NSUInteger greenPixels(UIView *root, CGFloat corner, NSInteger first) {
    UIView *board = rulersOverKeys(root.bounds.size.width, corner, UIColor.greenColor, first, NO);
    board.backgroundColor = UIColor.blackColor;
    [root addSubview:board];
    UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:board.bounds.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [board drawViewHierarchyInRect:board.bounds afterScreenUpdates:YES];
    }];
    [board removeFromSuperview];
    size_t w = CGImageGetWidth(image.CGImage), h = CGImageGetHeight(image.CGImage);
    NSMutableData *data = [NSMutableData dataWithLength:w * h * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(data.mutableBytes, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(context, CGRectMake(0, 0, w, h), image.CGImage);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    const uint8_t *p = data.bytes;
    NSUInteger green = 0;
    for (size_t i = 0; i < w * h; i++, p += 4) green += p[1] > 170 && p[0] < 70 && p[2] < 70;
    return green;
}

// Counts its text in its own way, like the fields of some apps.
@interface OddView : UITextView
@end
@implementation OddView
- (NSString *)textInRange:(UITextRange *)range { return [@"\u200b" stringByAppendingString:[super textInRange:range] ?: @""]; }
@end

static void runTests(UIView *root) {
    UITextView *view = [[UITextView alloc] initWithFrame:CGRectMake(20, 100, 340, 200)];
    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(20, 320, 340, 40)];
    [root addSubview:view];
    [root addSubview:field];
    [USDTextEngine.shared start];
    [view becomeFirstResponder];
    NSString *line = @"Wow that's an amazing keyboard";

    put(view, line, line.length);
    drag(1, USDPhaseMove, 5, USDSnapNone);
    check(@"dragging alone removes nothing", view.text, line);
    drag(1, USDPhaseCommit, 9, USDSnapNone);
    check(@"letters", view.text, @"Wow that's an amazing");
    drag(2, USDPhaseUndo, 0, USDSnapNone);
    check(@"restore", view.text, line);

    drag(3, USDPhaseMove, 2, USDSnapWord);
    drag(3, USDPhaseCommit, 2, USDSnapWord);
    check(@"whole word", view.text, @"Wow that's an amazing ");
    drag(12, USDPhaseUndo, 0, USDSnapNone);
    check(@"restore a whole word", view.text, line);
    put(view, @"one two three", 7);
    drag(13, USDPhaseCommit, 3, USDSnapNone);
    check(@"word in the middle", view.text, @"one  three");
    put(view, @"one two ", 8);
    drag(14, USDPhaseCommit, 1, USDSnapNone);
    check(@"only a space", view.text, @"one two");

    put(view, line, line.length);
    drag(4, USDPhaseMove, 12, USDSnapNone);
    drag(4, USDPhaseMove, 0, USDSnapNone);
    drag(4, USDPhaseCommit, 0, USDSnapNone);
    check(@"dragging back keeps it", view.text, line);
    drag(5, USDPhaseMove, 12, USDSnapNone);
    drag(5, USDPhaseCancel, 0, USDSnapNone);
    check(@"cancel", view.text, line);
    check(@"cursor after cancel", NSStringFromRange(view.selectedRange), NSStringFromRange(NSMakeRange(line.length, 0)));

    put(view, @"hi 👨‍👩‍👧‍👦🇪🇬é", @"hi 👨‍👩‍👧‍👦🇪🇬é".length);
    drag(6, USDPhaseCommit, 2, USDSnapNone);
    check(@"emoji stay whole", view.text, @"hi 👨‍👩‍👧‍👦");

    put(view, @"keep this end", 9);
    drag(7, USDPhaseCommit, 5, USDSnapNone);
    check(@"from the middle", view.text, @"keep end");
    drag(7, USDPhaseCommit, 5, USDSnapNone);
    check(@"a repeated message does nothing", view.text, @"keep end");
    put(view, @"short", 5);
    drag(8, USDPhaseCommit, 900, USDSnapNone);
    check(@"past the start", view.text, @"");

    put(view, @"one six three", 13);
    drag(60, USDPhaseCommit, 5, USDSnapNone);
    drag(61, USDPhaseCommit, 4, USDSnapNone);
    drag(62, USDPhaseCommit, 2, USDSnapNone);
    check(@"three removals", view.text, @"on");
    drag(63, USDPhaseDrawer, 0, USDSnapNone);
    check(@"the drawer opens", [NSString stringWithFormat:@"%d", tap(view.window, @"six")], @"1");
    check(@"the tapped text comes back", view.text, @"onsix ");
    drag(64, USDPhaseUndo, 0, USDSnapNone);
    check(@"swipe up still takes the newest", view.text, @"onsix e ");
    drag(65, USDPhaseDrawer, 0, USDSnapNone);
    check(@"what came back is gone from the drawer", [NSString stringWithFormat:@"%d", tap(view.window, @"six")], @"0");
    drag(66, USDPhaseMove, 0, USDSnapNone);
    drag(66, USDPhaseCancel, 0, USDSnapNone);

    NSString *(^inDrawer)(uint16_t, NSString *) = ^(uint16_t session, NSString *label) {
        drag(session, USDPhaseDrawer, 0, USDSnapNone);
        return [NSString stringWithFormat:@"%d", tap(view.window, label)];
    };
    put(view, @"hello world", 11);
    for (int i = 0; i < 5; i++) [view deleteBackward];
    check(@"normal backspace works", view.text, @"hello ");
    check(@"normal backspace goes in the drawer", inDrawer(70, @"world"), @"1");
    check(@"and comes back from it", view.text, @"hello world");
    view.selectedRange = NSMakeRange(0, 5);
    [view deleteBackward];
    drag(71, USDPhaseUndo, 0, USDSnapNone);
    check(@"a deleted selection comes back", view.text, @"hello world");
    put(view, @"happy days", 10);
    view.text = @"";
    [view insertText:@"h"];
    check(@"a sent message is not a delete", inDrawer(72, @"appy days"), @"0");
    put(view, @"typo", 4);
    [view deleteBackward];
    [view insertText:@"e"];
    check(@"one wrong letter stays out", inDrawer(73, @"o"), @"0");
    OddView *odd = [[OddView alloc] initWithFrame:CGRectMake(20, 380, 340, 60)];
    [root addSubview:odd];
    [odd becomeFirstResponder];
    put(odd, @"see you friday", 14);
    drag(74, USDPhaseCommit, 6, USDSnapNone);
    check(@"slides work in odd fields", odd.text, @"see you ");
    check(@"and go in the drawer", inDrawer(75, @"friday"), @"1");
    check(@"and come back", odd.text, @"see you friday");
    [odd removeFromSuperview];
    UITextField *plain = [[UITextField alloc] initWithFrame:CGRectMake(20, 380, 340, 40)];
    [root addSubview:plain];
    plain.text = @"one fig";
    [plain becomeFirstResponder];
    for (int i = 0; i < 3; i++) [plain deleteBackward];
    check(@"single-line fields too", inDrawer(76, @"fig"), @"1");
    plain.text = @"";
    plain.secureTextEntry = YES;
    plain.text = @"secret";
    for (int i = 0; i < 4; i++) [plain deleteBackward];
    plain.secureTextEntry = NO;
    check(@"passwords stay out", [inDrawer(77, @"cret") stringByAppendingString:inDrawer(78, @"secret")], @"00");
    [plain removeFromSuperview];
    [view becomeFirstResponder];
    drag(79, USDPhaseMove, 0, USDSnapNone);
    drag(79, USDPhaseCancel, 0, USDSnapNone);

    save(@"boss", @YES);
    USDPublishPrefs();
    NSString *(^boss)(void) = ^{ return findView(view.window, @"unsaid.boss").accessibilityValue ?: @"none"; };
    NSString *(^ko)(void) = ^{ return findView(view.window, @"unsaid.ko") ? @"yes" : @"no"; };
    NSString *rant = [@"" stringByPaddingToLength:100 withString:@"so anyway " startingAtIndex:0];
    put(view, @"too short to fight", 18);
    drag(100, USDPhaseMove, 5, USDSnapNone);
    check(@"a short message has no boss", boss(), @"none");
    drag(100, USDPhaseCancel, 0, USDSnapNone);
    put(view, rant, 100);
    drag(101, USDPhaseMove, 10, USDSnapNone);
    check(@"a long message has one, and the slide aims", boss(), @"90/100");
    drag(101, USDPhaseMove, 0, USDSnapNone);
    check(@"sliding back takes the aim off", boss(), @"100/100");
    drag(101, USDPhaseCommit, 25, USDSnapNone);
    check(@"letting go hits it", boss(), @"75/100");
    drag(102, USDPhaseUndo, 0, USDSnapNone);
    check(@"restored text heals it", boss(), @"100/100");
    view.selectedRange = NSMakeRange(50, 0);
    drag(103, USDPhaseCommit, 4000, USDSnapNone);
    check(@"text after the cursor counts too", [boss() stringByAppendingString:ko()], @"50/100no");
    view.selectedRange = NSMakeRange(50, 0);
    drag(104, USDPhaseCommit, 30, USDSnapNone);
    check(@"it stays in the fight when it gets short", boss(), @"20/100");
    drag(105, USDPhaseCommit, 4000, USDSnapNone);
    check(@"the last word is a K.O.", [boss() stringByAppendingString:ko()], @"0/100yes");
    [findView(view.window, @"unsaid.ko") removeFromSuperview];
    put(view, @"next", 4);
    drag(106, USDPhaseCommit, 2, USDSnapNone);
    check(@"after that the fight is over", [boss() stringByAppendingString:ko()], @"noneno");
    save(@"boss", nil);
    USDPublishPrefs();
    put(view, rant, 100);
    drag(107, USDPhaseMove, 10, USDSnapNone);
    check(@"no boss while it is off", boss(), @"none");
    drag(107, USDPhaseCancel, 0, USDSnapNone);

    int stat = 0;
    uint64_t counted = 0;
    notify_register_check(USD_NOTE_STAT, &stat);
    NSString *story = @"Hi there. How are you? I am fine";
    put(view, story, story.length);
    drag(20, USDPhaseCommit, 2, USDSnapSentence);
    check(@"whole sentence", view.text, @"Hi there. How are you? ");
    notify_get_state(stat, &counted);
    check(@"counter gets letters and words", @(counted).stringValue, @(USDPackStat(20, 9, 3)).stringValue);
    drag(21, USDPhaseCommit, 4, USDSnapSentence);
    check(@"the sentence before", view.text, @"Hi there. ");
    drag(22, USDPhaseCommit, 6, USDSnapNone);
    check(@"then letters", view.text, @"Hi t");
    drag(23, USDPhaseUndo, 0, USDSnapNone);
    drag(24, USDPhaseUndo, 0, USDSnapNone);
    check(@"restore twice", view.text, @"Hi there. How are you? ");
    drag(25, USDPhaseUndo, 0, USDSnapNone);
    check(@"restore three times", view.text, story);
    put(view, @"abcdefghijklmno", 15);
    for (uint16_t i = 0; i < 12; i++) drag(30 + i, USDPhaseCommit, 1, USDSnapNone);
    for (uint16_t i = 0; i < 12; i++) drag(50 + i, USDPhaseUndo, 0, USDSnapNone);
    check(@"history stops at ten", view.text, @"abcdefghijklm" );

    USDPrefs prefs = USDDefaultPrefs(), back;
    prefs.sounds = YES;
    prefs.effect = USDEffectBurn;
    prefs.crumble = prefs.sentences = NO;
    back = USDUnpackPrefs(USDPackPrefs(prefs));
    check(@"new settings survive the trip", [NSString stringWithFormat:@"%d%d%d%d%d", back.sounds, back.crumble, back.sentences, back.undo, back.effect], @"10013");
    prefs = USDDefaultPrefs();
    prefs.color = USD_COLOR_CUSTOM;
    prefs.custom = 0xFE12AB;
    prefs.style = USDStyleSelection;
    prefs.effect = USDEffectSurprise;
    prefs.sensitivity = 14;
    back = USDUnpackPrefs(USDPackPrefs(prefs));
    check(@"a picked color survives the trip", [NSString stringWithFormat:@"%d %06x %d %d %d", back.color, back.custom, back.style, back.effect, back.sensitivity], @"5 fe12ab 2 5 14");
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [[USDAccentColor(prefs) resolvedColorWithTraitCollection:root.traitCollection] getRed:&red green:&green blue:&blue alpha:&alpha];
    check(@"the picked color is used", [NSString stringWithFormat:@"%02lx%02lx%02lx", lround(red * 255), lround(green * 255), lround(blue * 255)], @"fe12ab");
    NSMutableString *ready = [NSMutableString new];
    for (NSInteger pack = 0; pack < USDPackCount; pack++) for (NSInteger i = 0; i < USDSoundCount; i++) [ready appendFormat:@"%d", USDSoundReady(i, pack)];
    check(@"iOS accepts all the sounds", ready, [@"" stringByPaddingToLength:56 withString:@"1" startingAtIndex:0]);
    prefs = USDDefaultPrefs();
    prefs.effect = USDEffectPixelate;
    prefs.pack = USDPackSamurai;
    prefs.theme = USDThemePixel;
    prefs.custom = 0xFFFFFF;
    prefs.combo = NO;
    back = USDUnpackPrefs(USDPackPrefs(prefs));
    check(@"pack, theme and combo survive the trip", [NSString stringWithFormat:@"%d %d %d %d %d %06x", back.effect, back.pack, back.theme, back.combo, back.drawer, back.custom], @"10 3 11 0 1 ffffff");
    check(@"combo counts up and runs out", [NSString stringWithFormat:@"%lu %lu %lu %lu", (unsigned long)USDComboAfter(0, 900), (unsigned long)USDComboAfter(1, 1),
        (unsigned long)USDComboAfter(4, 3), (unsigned long)USDComboAfter(7, 4)], @"1 2 5 1");
    check(@"no key shows around a ruler, older keys", @(greenPixels(root, 5, 0) + greenPixels(root, 5, 10)).stringValue, @"0");
    check(@"no key shows around a ruler, iOS 26 keys", @(greenPixels(root, 8.5, 0) + greenPixels(root, 8.5, 10)).stringValue, @"0");
    prefs = USDDefaultPrefs();
    prefs.theme = USDThemeFilm;
    prefs.pet = USDPetSamurai;
    prefs.boss = YES;
    prefs.custom = 0xFFFFFF;
    back = USDUnpackPrefs(USDPackPrefs(prefs));
    check(@"pet, boss and the last ruler survive the trip", [NSString stringWithFormat:@"%d %d %d %d %d %06x", back.theme, back.pet, back.boss, back.drawer, back.effect, back.custom], @"19 3 1 1 0 ffffff");
    NSMutableString *sizes = [NSMutableString new];
    for (NSInteger pet = USDPetCat; pet < USDPetCount; pet++) {
        CGSize size = [[USDPetView alloc] initWithPet:(USDPet)pet accent:UIColor.redColor].bounds.size;
        [sizes appendFormat:@"%.0fx%.0f ", size.width, size.height];
    }
    check(@"every pet is drawn", sizes, @"32x22 24x24 32x30 ");
    BOOL repeated = NO, unpicked = NO;
    USDEffect before = USDEffectSurprise;
    for (int i = 0; i < 200; i++) {
        USDEffect pick = USDPickEffect(USDEffectSurprise);
        repeated |= pick == before;
        unpicked |= pick == USDEffectSurprise || pick >= USDEffectCount;
        before = pick;
    }
    check(@"surprise always changes", [NSString stringWithFormat:@"%d%d", repeated, unpicked], @"00");
    NSString *starts = [NSString stringWithFormat:@"%ld%ld%ld%ld %ld%ld%ld%ld",
        (long)USDDragDecision(-6, 3, NO, YES), (long)USDDragDecision(-14, 4, NO, YES), (long)USDDragDecision(-3, -16, NO, YES), (long)USDDragDecision(9, 12, NO, YES),
        (long)USDDragDecision(-12, 2, YES, YES), (long)USDDragDecision(-26, 18, YES, YES), (long)USDDragDecision(4, -40, YES, YES), (long)USDDragDecision(-11, 14, NO, YES)];
    check(@"slides start, also after holding", starts, @"0231 0202");
    USDMessage sent = {7, USDPhaseMove, USDSnapSentence, 42}, got = {0};
    USDUnpackMessage(USDPackMessage(sent), &got);
    check(@"sentence mode survives the trip", [NSString stringWithFormat:@"%d %d %d", got.session, got.snap, got.count], @"7 2 42");
    for (NSString *key in @[@"totalLetters", @"totalWords", @"totalSwipes"])
        CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, CFSTR(USD_DOMAIN));
    USDCountStat(USDPackStat(1, 9, 3));
    USDCountStat(USDPackStat(2, 4, 1));
    check(@"totals add up", [NSString stringWithFormat:@"%ld %ld %ld", (long)USDReadInt(CFSTR("totalLetters"), 0),
        (long)USDReadInt(CFSTR("totalWords"), 0), (long)USDReadInt(CFSTR("totalSwipes"), 0)], @"13 4 2");

    [field becomeFirstResponder];
    field.text = @"one two";
    drag(9, USDPhaseCommit, 4, USDSnapNone);
    check(@"single-line field", field.text, @"one");
    field.text = @"one two";
    [field becomeFirstResponder];
    drag(15, USDPhaseCommit, 3, USDSnapNone);
    check(@"whole word in a single-line field", field.text, @"one ");
    field.secureTextEntry = YES;
    field.text = @"secret";
    [field becomeFirstResponder];
    notify_get_state(stat, &counted);
    drag(10, USDPhaseCommit, 3, USDSnapNone);
    NSString *left = field.text;
    uint64_t after = 0;
    notify_get_state(stat, &after);
    check(@"passwords are never counted", @(after).stringValue, @(counted).stringValue);
    drag(11, USDPhaseUndo, 0, USDSnapNone);
    check(@"passwords are never restored", field.text, left);

    // The tweak finds the backspace key through these.
    for (NSArray<NSString *> *api in @[@[@"UIKeyboardLayoutStar", @"didMoveToWindow"], @[@"UIKeyboardLayoutStar", @"keyHitTest:"],
                                       @[@"UIKBTree", @"name"], @[@"UIKBTree", @"representedString"], @[@"UIKBTree", @"frame"], @[@"UIKBTree", @"paddedFrame"]])
        check([api componentsJoinedByString:@" "],
              class_getInstanceMethod(NSClassFromString(api[0]), NSSelectorFromString(api[1])) ? @"here" : @"missing", @"here");

    printf(failures ? "RESULT %d failed\n" : "RESULT all passed\n", failures);
    fflush(stdout);
    exit(failures ? 1 : 0);
}

static UIViewController *settingsPage(NSString *look) {
    NSString *path = @"/System/Library/PrivateFrameworks/Preferences.framework/Preferences";
    if (!dlopen(path.UTF8String, RTLD_NOW | RTLD_GLOBAL) &&
        !dlopen([@(getenv("SIMULATOR_ROOT") ?: "") stringByAppendingString:path].UTF8String, RTLD_NOW | RTLD_GLOBAL)) printf("no Preferences: %s\n", dlerror());
    NSError *error;
    NSBundle *bundle = [NSBundle bundleWithPath:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UnsaidSettings.bundle"]];
    if (![bundle loadAndReturnError:&error]) printf("no page: %s\n", error.description.UTF8String);
    BOOL custom = [look isEqualToString:@"custom"] || [look isEqualToString:@"picker"];
    save(@"color", custom ? @(USD_COLOR_CUSTOM) : [look isEqualToString:@"purple"] ? @2 : nil);
    save(@"customColor", custom ? @0xFFD60A : nil);
    save(@"theme", [look isEqualToString:@"katana"] ? @(USDThemeKatana) : [look isEqualToString:@"petpage"] ? @(USDThemeGalaxy) : nil);
    save(@"pet", [look hasPrefix:@"pet"] ? @(USDPetCat) : nil);
    save(@"effect", [look isEqualToString:@"dice"] ? @(USDEffectSurprise) : nil);
    save(@"style", [look isEqualToString:@"purple"] ? @1 : nil);
    save(@"totalLetters", @12408);
    save(@"totalWords", @2316);
    save(@"totalSwipes", @871);
    UIViewController *page = [NSClassFromString(@"USDRootListController") new];
    page.title = @"Unsaid";
    return page;
}

// The drawer over the real keyboard, after a few removals.
static void showDrawer(UIView *root, BOOL combo) {
    UITextView *view = [[UITextView alloc] initWithFrame:CGRectMake(20, 140, root.bounds.size.width - 40, 220)];
    view.font = [UIFont systemFontOfSize:26];
    [root addSubview:view];
    [USDTextEngine.shared start];
    save(@"effect", @(USDEffectBurn));
    USDPublishPrefs();
    [view becomeFirstResponder];
    NSArray *lines = @[@"See you at eight", @"never mind", @"I was going to say something longer than one row can hold here", @"ok", @"Wow that's amazing"];
    [lines enumerateObjectsUsingBlock:^(NSString *line, NSUInteger i, BOOL *stop) {
        put(view, line, line.length);
        [view layoutIfNeeded];
        if (combo && i == 4) view.window.layer.speed = 0.07;
        drag(10 + i, USDPhaseCommit, 4000, USDSnapNone);
    }];
    if (!combo) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ drag(30, USDPhaseDrawer, 0, USDSnapNone); });
}

// A long message halfway through its fight, or just after the last hit.
static void showBoss(UIView *root, BOOL ko) {
    UITextView *view = [[UITextView alloc] initWithFrame:CGRectMake(20, 140, root.bounds.size.width - 40, 220)];
    view.font = [UIFont systemFontOfSize:22];
    [root addSubview:view];
    [USDTextEngine.shared start];
    save(@"boss", @YES);
    USDPublishPrefs();
    [view becomeFirstResponder];
    NSString *text = @"I have been thinking about what you said last night and honestly I do not even know where to start because";
    put(view, text, text.length);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        drag(1, USDPhaseCommit, 40, USDSnapNone);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (!ko) {
                drag(2, USDPhaseMove, 24, USDSnapNone);
                return;
            }
            view.window.layer.speed = 0.12;
            drag(2, USDPhaseCommit, 4000, USDSnapNone);
        });
    });
}

// Removes some text in slow motion, so a picture catches the dust in the air.
static void showEffect(UIView *root, NSInteger effect) {
    save(@"effect", @(effect));
    USDPublishPrefs();
    UITextView *view = [[UITextView alloc] initWithFrame:CGRectMake(20, 140, root.bounds.size.width - 40, 220)];
    view.font = [UIFont systemFontOfSize:26];
    [root addSubview:view];
    [USDTextEngine.shared start];
    [view becomeFirstResponder];
    put(view, @"Wow that's an amazing keyboard", 30);
    // The pictures are of the last frame drawn, so let the text appear first.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        // These two take longer to get going.
        view.window.layer.speed = effect == USDEffectBlackHole || effect == USDEffectMelt ? 0.115 : 0.07;
        drag(1, USDPhaseCommit, 16, USDSnapNone);
    });
}

static id part(id object, NSString *ivar) { return [object valueForKey:ivar]; }

@interface Delegate : UIResponder <UIApplicationDelegate>
@end

@implementation Delegate
@end

// iOS 27 only opens apps that use scenes.
@interface Scene : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation Scene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    NSString *look = NSProcessInfo.processInfo.arguments.lastObject;
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.backgroundColor = UIColor.systemBackgroundColor;
    BOOL test = [look isEqualToString:@"test"];
    NSUInteger effect = [@[@"dust", @"vacuum", @"shatter", @"burn", @"confetti", @"blackhole", @"glitch", @"melt", @"ink", @"pixelate"] indexOfObject:look];
    BOOL dust = effect != NSNotFound, drawer = [look isEqualToString:@"drawer"], combo = [look isEqualToString:@"combo"], rulers = [look hasPrefix:@"rulers"];
    BOOL pets = [@[@"pets", @"petslight", @"asleep"] containsObject:look], boss = [look isEqualToString:@"boss"] || [look isEqualToString:@"ko"];
    if (dust && effect >= USDEffectSurprise) effect++; // Surprise has no look of its own
    UIViewController *page = test || dust || drawer || combo || rulers || pets || boss ? [UIViewController new] : settingsPage(look);
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:page];
    self.window.overrideUserInterfaceStyle = [look hasSuffix:@"light"] ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    [self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (test) { runTests(page.view); return; }
        if (dust) { showEffect(page.view, effect); return; }
        if (drawer || combo) { showDrawer(page.view, combo); return; }
        if (boss) { showBoss(page.view, [look isEqualToString:@"ko"]); return; }
        if (rulers || pets) {
            UIView *board = rulersOverKeys(page.view.bounds.size.width, 5, UIColor.systemGray2Color, [look isEqualToString:@"rulersnew"] ? 10 : 0, pets);
            board.center = CGPointMake(board.center.x, page.view.bounds.size.height / 2 + 20);
            [page.view addSubview:board];
            if (pets && ![look isEqualToString:@"asleep"]) { // keep them running and eating
                __block NSUInteger bites = 0;
                [NSTimer scheduledTimerWithTimeInterval:0.12 repeats:YES block:^(NSTimer *timer) {
                    bites++;
                    for (USDRulerView *ruler in board.subviews) {
                        if (![ruler isKindOfClass:USDRulerView.class]) continue;
                        ruler.thumbX = ruler.bounds.size.width * (0.9 - 0.6 * (bites % 40) / 40.0);
                        [ruler showCount:bites % 40];
                    }
                }];
            }
            return;
        }
        UITableView *table = part(page, @"table");
        if ([look isEqualToString:@"bottom"]) {
            [table setContentOffset:CGPointMake(0, table.contentSize.height + table.adjustedContentInset.bottom - table.bounds.size.height) animated:NO];
        } else if ([look isEqualToString:@"middle"]) {
            [table setContentOffset:CGPointMake(0, 720) animated:NO];
        } else if ([look isEqualToString:@"petrow"]) {
            [table setContentOffset:CGPointMake(0, 480) animated:NO];
        } else if ([look isEqualToString:@"sounds"] || [look isEqualToString:@"dice"]) {
            [table setContentOffset:CGPointMake(0, 1180) animated:NO];
        } else if ([look isEqualToString:@"picker"]) {
            tap(table, @"Custom color");
        } else if ([look isEqualToString:@"reset"]) {
            ((void (*)(id, SEL))objc_msgSend)(page, NSSelectorFromString(@"resetStats"));
        } else {
            id header = part(page, @"_header");
            ((void (*)(id, SEL, NSUInteger))objc_msgSend)(header, NSSelectorFromString(@"showMarked:"), 16);
            USDRulerView *ruler = part(header, @"_ruler");
            ((void (*)(id, SEL, CGFloat))objc_msgSend)(ruler, NSSelectorFromString(@"setThumbX:"), 180);
        }
    });
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(Delegate.class)); }
}
