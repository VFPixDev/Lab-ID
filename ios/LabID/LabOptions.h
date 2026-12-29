#import <UIKit/UIKit.h>
#import "LabCore.h"
#import "LabAutoReply.h"
@interface LabOptionsController : UITableViewController
- (instancetype)initWithCore:(LabCore *)core autoReply:(LabAutoReply *)autoReply kind:(NSString *)kind changed:(void(^)(void))changed;
@end
