#import <UIKit/UIKit.h>

// The Trash Drawer: a card above the keyboard with the last removals, newest first.
// It lives in the app, so the text never leaves it.
@interface USDDrawer : UIView
// bottom is the top of the keyboard in the window. pick gets the row that was tapped.
+ (instancetype)showIn:(UIWindow *)window texts:(NSArray<NSString *> *)texts bottom:(CGFloat)bottom
                accent:(UIColor *)accent pick:(void (^)(NSUInteger row))pick;
- (void)close;
@end
