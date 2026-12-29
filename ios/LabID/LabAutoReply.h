#import <Foundation/Foundation.h>
#import "LabCore.h"
NSString *LabAutoDefaultText(void);
@interface LabAutoReply : NSObject
@property(nonatomic,readonly) BOOL busy;
@property(nonatomic,strong,readonly) NSArray *dialogs;
@property(nonatomic,copy) void(^changed)(void);
- (instancetype)initWithCore:(LabCore *)core;
- (void)setEnabled:(BOOL)enabled reply:(LabReply)reply;
- (void)checkOnEntry;
- (void)loadDialogs:(LabReply)reply;
- (void)suspend;
@end
