#import <UIKit/UIKit.h>
#import "Shared.h"

// Turns rows of characters into a small picture, one point for each character.
// 'r' becomes the accent color.
UIImage *USDPixelImage(const char *const *rows, UIColor *accent);

// The little character on top of the ruler. It runs with the thumb, eats what gets
// marked and falls asleep when nothing happens.
@interface USDPetView : UIView
- (instancetype)initWithPet:(USDPet)pet accent:(UIColor *)accent; // sizes itself
- (void)goTo:(CGPoint)center;
- (void)eat;
@property (nonatomic, readonly) BOOL asleep;
@end
