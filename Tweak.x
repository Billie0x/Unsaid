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
            static int token, statToken;
            USDPublishPrefs();
            notify_register_dispatch(USD_NOTE_RELOAD, &token, dispatch_get_main_queue(), ^(int t) {
                USDPublishPrefs();
            });
            notify_register_dispatch(USD_NOTE_STAT, &statToken, dispatch_get_main_queue(), ^(int t) {
                uint64_t state = 0;
                if (notify_get_state(t, &state) == NOTIFY_STATUS_OK) USDCountStat(state);
            });
        }
        [USDTextEngine.shared start];
        %init;
    }
}
