#import <UIKit/UIKit.h>
#import "Shared.h"

UIColor *USDAccentColor(USDPrefs prefs);
UIColor *USDColorOn(UIColor *background); // white, or near black on a light color

// The ruler hides a row of keys, so it reaches a little past them on every side.
// That, with corners this round, keeps the corners of the keys from showing.
static const CGFloat USDKeyOverlap = 2, USDRulerRadius = 10;
CGRect USDRulerFrame(CGRect grownKey, CGFloat width); // from the backspace key, grown by the overlap

// The ruler with the backspace thumb. Used by the keyboard and by the demo in Settings.
@interface USDRulerView : UIView
@property (nonatomic) CGFloat thumbX; // centre of the thumb
@property (nonatomic) BOOL cancelling;
@property (nonatomic) BOOL sentences; // taking whole sentences
- (instancetype)initWithFrame:(CGRect)frame thumbSize:(CGSize)size prefs:(USDPrefs)prefs; // color and theme
- (void)showCount:(NSUInteger)count;
- (void)appear; // grows out of the backspace key
- (void)leave;  // slides home, fades and removes itself
@end
