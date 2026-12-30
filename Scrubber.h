#import <UIKit/UIKit.h>
#import "Shared.h"

// Keyboard half: spots a drag that starts on backspace and draws the ruler.
@interface USDScrubber : NSObject <UIGestureRecognizerDelegate>
+ (void)attachToLayout:(UIView *)layout;
@end
