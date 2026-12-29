#import <UIKit/UIKit.h>
#import "LabCore.h"

@interface LabSettingsController : UITableViewController
@property(nonatomic,copy) NSString *lastError;
- (instancetype)initWithCore:(LabCore *)core actions:(NSDictionary *)actions;
- (void)refresh;
@end

@interface LabShellController : UITabBarController <UITabBarControllerDelegate>
@property(nonatomic,strong) NSArray<UIColor *> *idBottomColors;
@property(nonatomic,copy) void(^reselectID)(void);
- (void)refreshTabs;
- (void)applyPageBottomColors:(NSArray<UIColor *> *)colors;
@end

// Samples only a one-point edge strip in memory. No document screenshots are
// saved, exported, or logged; colors are used solely by the surrounding chrome.
NSArray<UIColor *> *LabEdgeColors(UIImage *image);
// Real login URL stays in memory; the card keeps a square quiet zone.
UIView *LabLoginQRCard(NSURL *url);
