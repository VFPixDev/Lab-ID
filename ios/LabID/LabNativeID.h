#import <UIKit/UIKit.h>
#import "LabCore.h"
@interface LabNativeIDController : UIViewController
@property(nonatomic,copy) void(^launched)(void);
- (instancetype)initWithCore:(LabCore *)core openOriginal:(void(^)(NSString *path))open;
@property(nonatomic,copy) void(^createPhoto)(void);
- (void)returnHome;
- (void)refresh;
- (void)suspend;
- (void)conceal;
- (void)resumeDisplay;
@end
