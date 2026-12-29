#import <UIKit/UIKit.h>
#import "LabCore.h"

@interface LabSettingsController : UITableViewController
@property(nonatomic,copy) NSString *lastError;
- (instancetype)initWithCore:(LabCore *)core actions:(NSDictionary *)actions;
- (void)refresh;
@end

@interface LabShellController : UITabBarController
- (void)refreshTabs;
@end

// Real login URL stays in memory; the card keeps a square quiet zone.
UIView *LabLoginQRCard(NSURL *url);
