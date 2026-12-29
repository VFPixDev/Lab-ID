#import "LabPhoneFlow.h"
#import <math.h>

#define CHECK(...) do{count++;if(!(__VA_ARGS__)){fprintf(stderr,"phone test failed at %d\n",__LINE__);return 1;}}while(0)
int main(void){@autoreleasepool{
 int count=0;
 NSString *number=@"+70000000000";
 NSString *good=@"https://id.vk.ru/not_robot_captcha?sid=synthetic%2Btest&opaque=value";
 NSURL *page=LabCaptchaURL(good);
 CHECK(page);
 for(id invalid in @[NSNull.null,@0,@"",@"https://id.vk.ru/not_robot_captcha?",@"https://id.vk.ru/not_robot_captcha",
   @"https://id.vk.ru/not_robot_captcha?sid=%ZZ",@"https://id.vk.ru/not_robot_captcha?sid=%2",
   @"http://id.vk.ru/not_robot_captcha?a=1",@"https://id.vk.ru.example.test/not_robot_captcha?a=1",
   @"https://id.vk.ru:443/not_robot_captcha?a=1",@"https://id.vk.ru@evil.test/not_robot_captcha?a=1",
   @"https://user@id.vk.ru/not_robot_captcha?a=1",@"https://id.vk.ru/login?a=1",
   @"https://id.vk.ru/not_robot_captcha?a=1#fragment",@"https://id.vk.ru/%6eot_robot_captcha?a=1",
   @"https://id.vk.ru/not_robot_captcha?a=1\nb=2",@"https://id.vk.ru/not_robot_captcha?a=1 b=2",
   @"https://id.vk.ru/not_robot_captcha/../login?a=1",[good stringByPaddingToLength:16385 withString:@"x" startingAtIndex:0]])
  CHECK(!LabCaptchaURL(invalid));
 NSURL *other=LabCaptchaURL(@"https://id.vk.ru/not_robot_captcha?sid=other");
 CHECK(LabCaptchaFrameAllowed(page,page,page,YES,@"https",@"id.vk.ru",443));
 CHECK(LabCaptchaFrameAllowed(page,page,page,YES,@"https",@"id.vk.ru",0));
 CHECK(!LabCaptchaFrameAllowed(page,page,page,NO,@"https",@"id.vk.ru",443));
 CHECK(!LabCaptchaFrameAllowed(page,other,page,YES,@"https",@"id.vk.ru",443));
 CHECK(!LabCaptchaFrameAllowed(page,page,other,YES,@"https",@"id.vk.ru",443));
 CHECK(!LabCaptchaFrameAllowed(page,page,page,YES,@"https",@"id.vk.ru",445));
 CHECK(!LabCaptchaFrameAllowed(page,page,page,YES,@"http",@"id.vk.ru",443));
 CHECK(!LabCaptchaFrameAllowed(page,page,page,YES,@"https",@"example.test",443));
 CHECK(!LabCaptchaFrameAllowed(nil,nil,nil,YES,@"https",@"id.vk.ru",0));
 CHECK([LabCaptchaToken(@{@"token":@"synthetic",@"requestId":@2})isEqual:@"synthetic"]);
 for(id invalid in @[@{},@"token",NSNull.null,@{@"token":NSNull.null},@{@"token":@"\n"},@{@"token":@" "},@{@"token":@0},@{@"token":@""}])CHECK(!LabCaptchaToken(invalid));
 CHECK(![[LabPhoneAttempt alloc]initWithPhone:@"+7" resend:NO connection:1]);
 CHECK(![[LabPhoneAttempt alloc]initWithPhone:number resend:NO connection:0]);
 for(int resend=0;resend<=1;resend++){
  LabPhoneAttempt *attempt=[[LabPhoneAttempt alloc]initWithPhone:number resend:resend connection:4];
  CHECK(![attempt challengeForError:@"captcha.validation-failed" now:10]);
  NSDictionary *initial=[attempt firstRequest];
  CHECK([initial isEqual:@{@"phone":number,@"type":resend?@"RESEND":@"START_AUTH",@"language":@"ru"}]);
  CHECK(![attempt firstRequest]);
  CHECK(![attempt challengeForError:@"network_failed" now:10]);
  CHECK(![attempt challengeForError:@"captcha.validation-failed" now:NAN]);
  CHECK([[attempt challengeForError:@"captcha.validation-failed" now:10]isEqual:@{@"source":@"auth",@"identifier":number}]);
  CHECK(![attempt challengeForError:@"captcha.validation-failed" now:10]);
  CHECK(![attempt challengeActiveAt:9]);CHECK(![attempt challengeActiveAt:INFINITY]);
  CHECK([attempt challengeActiveAt:309.99]);CHECK(![attempt challengeActiveAt:310]);
  NSDictionary *retry=[attempt retryWithToken:@"synthetic" connection:4 now:309.99];
  CHECK([retry isEqual:@{@"phone":number,@"type":resend?@"RESEND":@"START_AUTH",@"language":@"ru",@"captchaToken":@"synthetic"}]);
  CHECK(![attempt retryWithToken:@"synthetic" connection:4 now:309.99]);
  CHECK(![attempt challengeForError:@"captcha.validation-failed" now:309.99]);
 }
 for(int cancel=0;cancel<4;cancel++){
  LabPhoneAttempt *attempt=[[LabPhoneAttempt alloc]initWithPhone:number resend:NO connection:4];
  [attempt firstRequest];[attempt challengeForError:@"captcha.validation-failed" now:10];
  if(cancel==0)[attempt cancel];
  CHECK(![attempt retryWithToken:cancel==1?@"":@"synthetic" connection:cancel==2?5:4 now:cancel==3?310:20]);
  CHECK(![attempt retryWithToken:@"synthetic" connection:4 now:21]);
 }
 NSDictionary *info=LabPhoneCodeInfo(@{@"token":@"synthetic",@"codeLength":@5,@"altActionDuration":@45001});
 CHECK([[info objectForKey:@"codeLength"]isEqual:@5]);CHECK([[info objectForKey:@"retryAfter"]isEqual:@46]);
 CHECK([[LabPhoneCodeInfo(@{@"token":@"x"})objectForKey:@"retryAfter"]isEqual:@60]);
 CHECK([[LabPhoneCodeInfo(@{@"token":@"x",@"error":NSNull.null,@"codeLength":NSNull.null})objectForKey:@"codeLength"]isEqual:@6]);
 CHECK([[LabPhoneCodeInfo(@{@"token":@"x",@"altActionDuration":@0})objectForKey:@"retryAfter"]isEqual:@1]);
 CHECK([[LabPhoneCodeInfo(@{@"token":@"x",@"altActionDuration":@700000})objectForKey:@"retryAfter"]isEqual:@600]);
 for(id invalid in @[@{},NSNull.null,@{@"token":@"x",@"error":@"failed"},@{@"token":@"x",@"codeLength":@(YES)},@{@"token":@"x",@"codeLength":@4.1},@{@"token":@"x",@"callOutParams":@{}},@{@"token":@""}])
  CHECK(!LabPhoneCodeInfo(invalid));
 printf("Native phone and CAPTCHA: %d synthetic assertions passed\n",count);
 return 0;
}}
