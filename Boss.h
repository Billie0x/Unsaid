#import <UIKit/UIKit.h>
#import "Shared.h"

// Only a message this long is worth a fight.
static const NSUInteger USDBossMinimum = 60;

// Boss Fight: a long message gets a health bar at the top of the screen.
// Health is how much of the message is left.
@interface USDBoss : NSObject
@property (nonatomic, readonly) UIView *card; // nil when nobody is fighting
// While dragging: the part of the bar that would go is shown in another color.
- (void)aimAt:(NSUInteger)left of:(NSUInteger)length field:(id)field window:(UIWindow *)window;
// Let go. Nothing left means K.O.; returns YES then.
- (BOOL)hit:(NSUInteger)left accent:(UIColor *)accent;
- (void)heal:(NSUInteger)length field:(id)field; // text came back
- (void)leave:(NSTimeInterval)delay;
@end
