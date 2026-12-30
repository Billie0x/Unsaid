// A small app for the simulator. "test" checks TextEngine against real text fields;
// anything else opens the real settings page for a screenshot.
#import <dlfcn.h>
#import <objc/message.h>
#import "../../RulerView.h"
#import "../../TextEngine.h"

static int failures;

static void check(NSString *what, NSString *got, NSString *want) {
    BOOL ok = [got isEqualToString:want];
    failures += !ok;
    printf("%s %s: \"%s\"%s\n", ok ? "PASS" : "FAIL", what.UTF8String, got.UTF8String,
           ok ? "" : [NSString stringWithFormat:@" expected \"%@\"", want].UTF8String);
}

static void drag(uint16_t session, USDPhase phase, uint16_t count, BOOL words) {
    [USDTextEngine.shared handle:(USDMessage){session, phase, words, count}];
}

static void put(UITextView *view, NSString *text, NSUInteger cursor) {
    view.text = text;
    view.selectedRange = NSMakeRange(cursor, 0);
}

static void runTests(UIView *root) {
    UITextView *view = [[UITextView alloc] initWithFrame:CGRectMake(20, 100, 340, 200)];
    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(20, 320, 340, 40)];
    [root addSubview:view];
    [root addSubview:field];
    [USDTextEngine.shared start];
    [view becomeFirstResponder];
    NSString *line = @"Wow that's an amazing keyboard";

    put(view, line, line.length);
    drag(1, USDPhaseMove, 5, NO);
    check(@"dragging alone removes nothing", view.text, line);
    drag(1, USDPhaseCommit, 9, NO);
    check(@"letters", view.text, @"Wow that's an amazing");
    drag(2, USDPhaseUndo, 0, NO);
    check(@"restore", view.text, line);

    drag(3, USDPhaseMove, 2, YES);
    drag(3, USDPhaseCommit, 2, YES);
    check(@"whole word", view.text, @"Wow that's an amazing ");
    drag(12, USDPhaseUndo, 0, NO);
    check(@"restore a whole word", view.text, line);
    put(view, @"one two three", 7);
    drag(13, USDPhaseCommit, 3, NO);
    check(@"word in the middle", view.text, @"one  three");
    put(view, @"one two ", 8);
    drag(14, USDPhaseCommit, 1, NO);
    check(@"only a space", view.text, @"one two");

    put(view, line, line.length);
    drag(4, USDPhaseMove, 12, NO);
    drag(4, USDPhaseMove, 0, NO);
    drag(4, USDPhaseCommit, 0, NO);
    check(@"dragging back keeps it", view.text, line);
    drag(5, USDPhaseMove, 12, NO);
    drag(5, USDPhaseCancel, 0, NO);
    check(@"cancel", view.text, line);
    check(@"cursor after cancel", NSStringFromRange(view.selectedRange), NSStringFromRange(NSMakeRange(line.length, 0)));

    put(view, @"hi 👨‍👩‍👧‍👦🇪🇬é", @"hi 👨‍👩‍👧‍👦🇪🇬é".length);
    drag(6, USDPhaseCommit, 2, NO);
    check(@"emoji stay whole", view.text, @"hi 👨‍👩‍👧‍👦");

    put(view, @"keep this end", 9);
    drag(7, USDPhaseCommit, 5, NO);
    check(@"from the middle", view.text, @"keep end");
    drag(7, USDPhaseCommit, 5, NO);
    check(@"a repeated message does nothing", view.text, @"keep end");
    put(view, @"short", 5);
    drag(8, USDPhaseCommit, 900, NO);
    check(@"past the start", view.text, @"");

    [field becomeFirstResponder];
    field.text = @"one two";
    drag(9, USDPhaseCommit, 4, NO);
    check(@"single-line field", field.text, @"one");
    field.text = @"one two";
    [field becomeFirstResponder];
    drag(15, USDPhaseCommit, 3, NO);
    check(@"whole word in a single-line field", field.text, @"one ");
    field.secureTextEntry = YES;
    field.text = @"secret";
    [field becomeFirstResponder];
    drag(10, USDPhaseCommit, 3, NO);
    NSString *left = field.text;
    drag(11, USDPhaseUndo, 0, NO);
    check(@"passwords are never restored", field.text, left);

    printf(failures ? "RESULT %d failed\n" : "RESULT all passed\n", failures);
    fflush(stdout);
    exit(failures ? 1 : 0);
}

static void save(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, CFSTR(USD_DOMAIN));
}

static UIViewController *settingsPage(NSString *look) {
    NSString *path = @"/System/Library/PrivateFrameworks/Preferences.framework/Preferences";
    if (!dlopen(path.UTF8String, RTLD_NOW | RTLD_GLOBAL) &&
        !dlopen([@(getenv("SIMULATOR_ROOT") ?: "") stringByAppendingString:path].UTF8String, RTLD_NOW | RTLD_GLOBAL)) printf("no Preferences: %s\n", dlerror());
    NSError *error;
    NSBundle *bundle = [NSBundle bundleWithPath:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UnsaidSettings.bundle"]];
    if (![bundle loadAndReturnError:&error]) printf("no page: %s\n", error.description.UTF8String);
    save(@"color", [look isEqualToString:@"purple"] ? @2 : nil);
    save(@"style", [look isEqualToString:@"purple"] ? @1 : nil);
    UIViewController *page = [NSClassFromString(@"USDRootListController") new];
    page.title = @"Unsaid";
    return page;
}

static id part(id object, NSString *ivar) { return [object valueForKey:ivar]; }

@interface Delegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation Delegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    NSString *look = NSProcessInfo.processInfo.arguments.lastObject;
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.backgroundColor = UIColor.systemBackgroundColor;
    BOOL test = [look isEqualToString:@"test"];
    UIViewController *page = test ? [UIViewController new] : settingsPage(look);
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:page];
    self.window.overrideUserInterfaceStyle = [look isEqualToString:@"light"] ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    [self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (test) { runTests(page.view); return; }
        UITableView *table = part(page, @"table");
        if ([look isEqualToString:@"bottom"]) {
            [table setContentOffset:CGPointMake(0, table.contentSize.height + table.adjustedContentInset.bottom - table.bounds.size.height) animated:NO];
        } else {
            id header = part(page, @"_header");
            ((void (*)(id, SEL, NSUInteger))objc_msgSend)(header, NSSelectorFromString(@"showMarked:"), 16);
            USDRulerView *ruler = part(header, @"_ruler");
            ((void (*)(id, SEL, CGFloat))objc_msgSend)(ruler, NSSelectorFromString(@"setThumbX:"), 180);
        }
    });
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(Delegate.class)); }
}
