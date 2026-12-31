#import <UIKit/UIKit.h>
#import "Shared.h"

// Turns Surprise into one of the others, never the same twice in a row.
USDEffect USDPickEffect(USDEffect effect);

// How many removals in a row this makes, when the last one was this long ago.
static inline NSUInteger USDComboAfter(NSUInteger combo, CFTimeInterval gap) {
    return gap <= 3.5 ? MIN(combo + 1, 99) : 1;
}
NSUInteger USDComboHit(void); // counts one more removal, now
void USDComboReset(void);

// Areas are in window coordinates. Both do nothing with Reduce Motion on.

// Call before the text goes. Vacuum pulls it towards target, the backspace key.
// A combo above 1 makes everything bigger and shows a counter.
void USDPlayRemoval(UIWindow *window, NSArray<NSValue *> *rects, USDEffect effect, UIColor *accent, CGPoint target, NSUInteger combo);
// Call after text came back: it lights up for a moment.
void USDPlayRestore(UIWindow *window, NSArray<NSValue *> *rects, UIColor *accent);
