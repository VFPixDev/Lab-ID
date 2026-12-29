#import <Foundation/Foundation.h>

// The editable part contains only the national number. The country code is a fixed accessory.
NSString *LabPhoneEdit(NSString *text, NSRange range, NSString *replacement, NSUInteger *caret);
NSString *LabPhoneDestination(NSString *local);

// Each instance belongs to a single explicit user action and one MAX socket.
// It never stores the CAPTCHA token.
@interface LabPhoneAttempt : NSObject {
    NSString *_phone;
    NSUInteger _connection;
    BOOL _resend;
    NSTimeInterval _challengeStart;
    NSInteger _phase;
}
- (instancetype)initWithPhone:(NSString *)phone resend:(BOOL)resend connection:(NSUInteger)connection;
@property(nonatomic,readonly) NSUInteger connection;
@property(nonatomic,readonly) NSString *phone;
- (NSDictionary *)firstRequest;
- (NSDictionary *)challengeForError:(NSString *)error now:(NSTimeInterval)now;
- (BOOL)challengeActiveAt:(NSTimeInterval)now;
- (NSDictionary *)retryWithToken:(NSString *)token connection:(NSUInteger)connection now:(NSTimeInterval)now;
- (void)cancel;
@end

NSURL *LabCaptchaURL(id raw);
BOOL LabCaptchaFrameAllowed(NSURL *expected, NSURL *current, NSURL *frame, BOOL main, NSString *scheme, NSString *host, NSInteger port);
NSString *LabCaptchaToken(id message);
NSDictionary *LabPhoneCodeInfo(id response);
