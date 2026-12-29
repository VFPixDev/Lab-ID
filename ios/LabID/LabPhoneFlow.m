#import "LabPhoneFlow.h"
#import <math.h>
#ifdef __APPLE__
#import <CoreFoundation/CoreFoundation.h>
#endif

static BOOL Number(id v) {
    if(![v isKindOfClass:NSNumber.class]||!isfinite([v doubleValue]))return NO;
#ifdef __APPLE__
    return CFGetTypeID((__bridge CFTypeRef)v)!=CFBooleanGetTypeID();
#else
    return strcmp([v objCType],@encode(BOOL))!=0;
#endif
}

static BOOL Credential(id text, NSUInteger limit) {
    return [text isKindOfClass:NSString.class]&&[text length]>0&&[text length]<=limit&&
        [text rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location==NSNotFound&&
        [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;
}

NSURL *LabCaptchaURL(id raw) {
    NSString *prefix=@"https://id.vk.ru/not_robot_captcha?";
    if(!Credential(raw,16384)||![raw hasPrefix:prefix]||[raw length]<=prefix.length||
       [raw containsString:@"#"]||[raw containsString:@"\\"])return nil;
    NSCharacterSet *hex=[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    for(NSUInteger i=prefix.length;i<[raw length];i++){
        if([raw characterAtIndex:i]!='%')continue;
        if(i+2>=[raw length]||![hex characterIsMember:[raw characterAtIndex:i+1]]||
           ![hex characterIsMember:[raw characterAtIndex:i+2]])return nil;
        i+=2;
    }
    NSURLComponents *parts=[NSURLComponents componentsWithString:raw];
    NSURL *url=[NSURL URLWithString:raw];
    if(![parts.scheme isEqual:@"https"]||![parts.host isEqual:@"id.vk.ru"]||
       parts.user||parts.password||parts.port||parts.fragment||
       ![parts.path isEqual:@"/not_robot_captcha"]||![url.absoluteString isEqual:raw])return nil;
    return url;
}

BOOL LabCaptchaFrameAllowed(NSURL *expected, NSURL *current, NSURL *frame, BOOL main, NSString *scheme, NSString *host, NSInteger port) {
    return main&&[scheme isEqual:@"https"]&&[host isEqual:@"id.vk.ru"]&&(port==0||port==443)&&
        LabCaptchaURL(expected.absoluteString)!=nil&&[expected.absoluteString isEqual:current.absoluteString]&&
        [expected.absoluteString isEqual:frame.absoluteString];
}

NSString *LabCaptchaToken(id message) {
    if(![message isKindOfClass:NSDictionary.class])return nil;
    id token=[message objectForKey:@"token"];
    return Credential(token,16384)?token:nil;
}

NSDictionary *LabPhoneCodeInfo(id response) {
    if(![response isKindOfClass:NSDictionary.class])return nil;
    id error=[response objectForKey:@"error"];
    if(error&&error!=NSNull.null)return nil;
    id token=[response objectForKey:@"token"], call=[response objectForKey:@"callOutParams"];
    if(!Credential(token,8192)||(call&&call!=NSNull.null))return nil;
    id length=[response objectForKey:@"codeLength"], ms=[response objectForKey:@"altActionDuration"];
    NSInteger digits=6;
    if(length&&length!=NSNull.null) {
        if(!Number(length)||[length doubleValue]<4||[length doubleValue]>8||[length doubleValue]!=[length integerValue])return nil;
        digits=[length integerValue];
    }
    NSTimeInterval wait=Number(ms)?fmin(600,fmax(1,ceil([ms doubleValue]/1000))):60;
    return @{@"token":token,@"codeLength":@(digits),@"retryAfter":@(wait)};
}

enum { Ready, Requested, Challenge, Finished };
@implementation LabPhoneAttempt
@synthesize connection=_connection,phone=_phone;
- (instancetype)initWithPhone:(NSString *)phone resend:(BOOL)resend connection:(NSUInteger)connection {
    if(!connection||![phone isKindOfClass:NSString.class]||phone.length!=12||![phone hasPrefix:@"+7"]||
       [[phone substringFromIndex:2]rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"]invertedSet]].location!=NSNotFound)return nil;
    if((self=[super init])){_phone=[phone copy];_connection=connection;_resend=resend;}
    return self;
}
- (NSDictionary *)firstRequest {
    if(_phase!=Ready)return nil;
    _phase=Requested;
    return @{@"phone":_phone,@"type":_resend?@"RESEND":@"START_AUTH",@"language":@"ru"};
}
- (NSDictionary *)challengeForError:(NSString *)error now:(NSTimeInterval)now {
    if(_phase!=Requested||![error isEqual:@"captcha.validation-failed"]||!isfinite(now)||now<0)return nil;
    _phase=Challenge;_challengeStart=now;
    return @{@"source":@"auth",@"identifier":_phone};
}
- (BOOL)challengeActiveAt:(NSTimeInterval)now {
    return _phase==Challenge&&isfinite(now)&&now>=_challengeStart&&now-_challengeStart<300;
}
- (NSDictionary *)retryWithToken:(NSString *)token connection:(NSUInteger)connection now:(NSTimeInterval)now {
    BOOL valid=[self challengeActiveAt:now]&&connection==_connection&&Credential(token,16384);
    _phase=Finished;
    if(!valid)return nil;
    return @{@"phone":_phone,@"type":_resend?@"RESEND":@"START_AUTH",@"language":@"ru",@"captchaToken":token};
}
- (void)cancel {_phase=Finished;}
@end
