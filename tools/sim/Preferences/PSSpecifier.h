// Just enough of the private headers for the simulator build.
#import <UIKit/UIKit.h>
@interface PSSpecifier : NSObject
@property (nonatomic, strong) NSString *identifier;
- (id)propertyForKey:(NSString *)key;
- (void)setProperty:(id)value forKey:(NSString *)key;
@end
