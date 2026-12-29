#import <Foundation/Foundation.h>
#import <LocalAuthentication/LocalAuthentication.h>
typedef void (^LabReply)(id value, NSString *error);
NSData *LabFrame(int command,int sequence,int opcode,id payload);
NSDictionary *LabParse(NSData *data);
NSDictionary *LabParseDetailed(NSData *data,NSDictionary **diagnostic);
NSDictionary *LabQRParameters(id value);
// Fixed labels only; no payload values are returned for diagnostics.
NSString *LabQRConfirmationState(id value);
NSString *LabReplyError(int command,int opcode,id payload);
NSString *LabSafeError(NSString *error);
NSDictionary *LabLinkShape(NSURL *url);
BOOL LabCallback(NSURL *url,BOOL strict);
BOOL LabAllowedAPI(NSString *raw);
BOOL LabProfileDeleteNeedsConfirmation(NSString *url,NSString *method);
NSDictionary *LabCallbackLaunch(id value);
NSDictionary *LabAppLink(NSURL *url);
NSString *LabJSON(id value);
NSString *LabBusinessError(NSString *value);
NSDictionary *LabLaunchAuthorization(NSArray *items,NSString *start);
@interface LabCore : NSObject
@property(nonatomic,strong) NSMutableDictionary *record;
@property(nonatomic,strong) NSMutableArray *events;
@property(nonatomic,copy) NSString *screenDescription;
@property(nonatomic,copy) NSString *signedData;
@property(nonatomic,copy) NSString *pendingState;
@property(nonatomic,strong) NSDate *pendingStateUntil;
@property(nonatomic,strong) NSDate *photoUntil;
@property(nonatomic,strong) NSURL *lastLaunch;
@property(nonatomic,copy) void (^changed)(void);
- (NSDictionary *)preferences;
- (BOOL)savePreferences:(NSDictionary *)values;
- (BOOL)saveAutoReplyState:(NSDictionary *)state;
- (BOOL)hasLogin;
- (void)connect:(LabReply)reply;
- (NSUInteger)activeConnectionID;
- (void)setTransportActive:(BOOL)active;
- (void)request:(int)opcode payload:(id)payload onConnection:(NSUInteger)connection reply:(LabReply)reply;
- (void)request:(int)opcode payload:(id)payload reply:(LabReply)reply;
- (void)launch:(NSString *)start reply:(LabReply)reply;
- (void)acceptLogin:(id)value reply:(LabReply)reply;
- (void)acceptLogin:(id)value guard:(BOOL(^)(void))guard reply:(LabReply)reply;
- (void)api:(NSURL *)url method:(NSString *)method body:(NSString *)body reply:(LabReply)reply;
- (void)callback:(NSURL *)url reply:(LabReply)reply;
- (void)storage:(NSString *)event args:(NSDictionary *)args reply:(LabReply)reply;
- (NSDictionary *)biometryInfo;
- (void)offerUnlockContext:(LAContext *)context;
- (void)cancelBiometry;
- (void)shutdown;
- (void)biometry:(NSString *)event args:(NSDictionary *)args reply:(LabReply)reply;
- (void)log:(NSString *)event fields:(NSDictionary *)fields;
- (void)close;
- (BOOL)logout;
- (BOOL)cancelExternal;
- (BOOL)beginPhoto;
@end
