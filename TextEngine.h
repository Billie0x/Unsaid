#import <UIKit/UIKit.h>
#import "Shared.h"

USDPrefs USDCurrentPrefs(void);
UIColor *USDAccentColor(USDPrefs prefs);

// App half: marks, deletes and restores text in the focused field.
@interface USDTextEngine : NSObject
+ (instancetype)shared;
- (void)start;
// YES when the focused text field lives in this process (iOS 15 and 16).
- (BOOL)canHandleLocally;
- (void)handle:(USDMessage)message;
@end
