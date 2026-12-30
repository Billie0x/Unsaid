#import <UIKit/UIKit.h>
#import "Scrubber.h"
#import "TextEngine.h"

@interface UIKeyboardLayoutStar : UIView
@end

%hook UIKeyboardLayoutStar
- (void)didMoveToWindow {
    %orig;
    if (self.window) [USDScrubber attachToLayout:self];
}
%end

%ctor {
    @autoreleasepool {
        if ([NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
            // SpringBoard shares the settings with processes that cannot read them.
            static int token;
            USDPublishPrefs();
            notify_register_dispatch(USD_NOTE_RELOAD, &token, dispatch_get_main_queue(), ^(int t) {
                USDPublishPrefs();
            });
        }
        [USDTextEngine.shared start];
        %init;
    }
}
