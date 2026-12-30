#import "PSSpecifier.h"
@interface PSListController : UIViewController <UITableViewDataSource, UITableViewDelegate> {
    NSMutableArray *_specifiers;
}
@property (nonatomic, readonly) UITableView *table;
- (NSArray *)specifiers;
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (void)reloadSpecifiers;
- (UITableViewStyle)tableViewStyle;
@end
