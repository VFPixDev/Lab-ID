#import "LabPhoneFlow.h"
#import <math.h>

#define CHECK(...) do{count++;if(!(__VA_ARGS__)){fprintf(stderr,"phone test failed at %d\n",__LINE__);return 1;}}while(0)
int main(void){@autoreleasepool{
 int count=0;
 // The +7 prefix never participates in selections or backspace.
 NSUInteger caret=0;
 NSString *local=@"",*digits=@"9000000000",*formatted=@"(900) 000-00-00";
 for(NSUInteger i=0;i<digits.length;i++){
  local=LabPhoneEdit(local,NSMakeRange(caret,0),[digits substringWithRange:NSMakeRange(i,1)],&caret);
  CHECK(caret==local.length);
  if(i==0)CHECK([local isEqual:@"(9"]);
  if(i==2)CHECK([local isEqual:@"(900)"]);
  if(i<9)CHECK(!LabPhoneDestination(local));
 }
 CHECK([local isEqual:formatted]);
 CHECK([LabPhoneDestination(local)isEqual:@"+79000000000"]);
 CHECK(!LabPhoneEdit(local,NSMakeRange(caret,0),@"2",NULL));
 for(NSUInteger i=10;i>0;i--){
  CHECK(caret>0);
  local=LabPhoneEdit(local,NSMakeRange(caret-1,1),@"",&caret);
  CHECK(caret==local.length);
 }
 CHECK([local isEqual:@""]&&caret==0);
 for(NSString *paste in @[@"+7 (900) 000-00-00",@"+79000000000",@"79000000000",@"8 (900) 000-00-00",@"9000000000"]){
  NSString *value=LabPhoneEdit(@"(12",NSMakeRange(3,0),paste,&caret);
  CHECK([value isEqual:formatted]&&caret==formatted.length);
  CHECK([LabPhoneDestination(value)isEqual:@"+79000000000"]);
 }
 CHECK([LabPhoneEdit(formatted,NSMakeRange(2,1),@"4",&caret)isEqual:@"(940) 000-00-00"]&&caret==3);
 CHECK([LabPhoneEdit(formatted,NSMakeRange(9,1),@"",&caret)isEqual:@"(900) 000-00-0"]&&caret==8);
 CHECK([LabPhoneEdit(formatted,NSMakeRange(0,formatted.length),@"",&caret)isEqual:@""]&&caret==0);
 CHECK([LabPhoneDestination(LabPhoneEdit(@"",NSMakeRange(0,0),@"7000000000",NULL))isEqual:@"+77000000000"]);
 CHECK(!LabPhoneEdit(@"",NSMakeRange(0,0),@"+19000000000",NULL));
 CHECK(!LabPhoneEdit(@"",NSMakeRange(NSNotFound,1),@"9",NULL));
 CHECK(!LabPhoneEdit(@"",NSMakeRange(0,0),@"9000000000000",NULL));
 CHECK(!LabPhoneDestination(@"(900) 000-00-0"));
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
