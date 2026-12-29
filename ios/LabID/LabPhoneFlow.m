#import "LabPhoneFlow.h"
#import <math.h>
#ifdef __APPLE__
#import <CoreFoundation/CoreFoundation.h>
#endif

static NSString *PhoneDigits(NSString *text) {
    NSCharacterSet *other=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    return [[text componentsSeparatedByCharactersInSet:other] componentsJoinedByString:@""];
}

NSString *LabPhoneDestination(NSString *local) {
    NSString *digits=PhoneDigits(local);
    return digits.length==10?[@"+7" stringByAppendingString:digits]:nil;
}

NSString *LabPhoneEdit(NSString *text, NSRange range, NSString *replacement, NSUInteger *caret) {
    if(range.location>text.length||range.length>text.length-range.location||replacement.length>64)return nil;
    NSString *insert=PhoneDigits(replacement);
    NSString *clean=[replacement stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    BOOL international=[clean hasPrefix:@"+"];
    if(international&&![insert hasPrefix:@"7"])return nil;
    if(international||(insert.length==11&&([insert hasPrefix:@"7"]||[insert hasPrefix:@"8"])))
        insert=[insert substringFromIndex:1];
    if(replacement.length&&!insert.length)return nil;
    // AutoFill can insert the entire number while an earlier attempt is still in the field.
    if(insert.length==10)range=NSMakeRange(0,text.length);
    NSString *digits=PhoneDigits(text);
    NSUInteger start=PhoneDigits([text substringToIndex:range.location]).length;
    NSUInteger count=PhoneDigits([text substringWithRange:range]).length;
    if(!replacement.length&&range.length&&!count&&start){
        // Backspace over a separator should delete the preceding digit.
        start--;count=1;
    }
    digits=[digits stringByReplacingCharactersInRange:NSMakeRange(start,count) withString:insert];
    if(digits.length>10)return nil;
    NSMutableString *result=[NSMutableString string];
    NSUInteger position=0;
    for(NSUInteger i=0;i<digits.length;i++){
        if(i==0)[result appendString:@"("];
        if(i==3)[result appendString:@" "];
        if(i==6||i==8)[result appendString:@"-"];
        if(i==start+insert.length)position=result.length;
        [result appendString:[digits substringWithRange:NSMakeRange(i,1)]];
        if(i==2)[result appendString:@")"];
    }
    if(caret)*caret=start+insert.length==digits.length?result.length:position;
    return result;
}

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
