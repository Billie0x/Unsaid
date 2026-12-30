#import <UIKit/UIKit.h>
#import "Shared.h"

static const CGFloat kStartDistance = 12;     // travel before a press becomes a drag
static const CGFloat kLateStartDistance = 20; // the same once backspace is already held down

typedef NS_ENUM(NSInteger, USDDragStart) {
    USDDragWait,
    USDDragGiveUp,
    USDDragLeft,
    USDDragUp,
};

// What a finger that moved this far from where it landed is doing.
static inline USDDragStart USDDragDecision(CGFloat dx, CGFloat dy, BOOL late, BOOL allowsUpward) {
    // Thumbs move in an arc, so a slide to the left is rarely level.
    BOOL leftward = dx < 0 && fabs(dx) >= fabs(dy) * 0.7;
    if (late) return leftward && -dx >= kLateStartDistance ? USDDragLeft : USDDragWait;
    if (hypot(dx, dy) < kStartDistance) return USDDragWait;
    if (allowsUpward && dy < 0 && fabs(dy) > fabs(dx) * 1.5) return USDDragUp;
    return leftward ? USDDragLeft : USDDragGiveUp;
}

// Keyboard half: spots a drag that starts on backspace and draws the ruler.
@interface USDScrubber : NSObject <UIGestureRecognizerDelegate>
+ (void)attachToLayout:(UIView *)layout;
@end
