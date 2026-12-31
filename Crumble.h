#import <UIKit/UIKit.h>
#import "Shared.h"

// Turns Surprise into one of the others, never the same twice in a row.
USDEffect USDPickEffect(USDEffect effect);

// Areas are in window coordinates. Both do nothing with Reduce Motion on.

// Call before the text goes. Vacuum pulls it towards target, the backspace key.
void USDPlayRemoval(UIWindow *window, NSArray<NSValue *> *rects, USDEffect effect, UIColor *accent, CGPoint target);
// Call after text came back: it lights up for a moment.
void USDPlayRestore(UIWindow *window, NSArray<NSValue *> *rects, UIColor *accent);
