#import "LabCore.h"
#import "LabLoginFlow.h"
int main(int argc,char **argv){@autoreleasepool{
 if(argc!=2)return 2;NSData *bytes=[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];NSArray *vectors=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL];if(![vectors isKindOfClass:NSArray.class]||vectors.count!=37){fprintf(stderr,"expected 37 shared protocol vectors\n");return 2;}int count=0;
 for(NSDictionary *vector in vectors){NSData *wire=[[NSData alloc]initWithBase64EncodedString:[vector objectForKey:@"frame"] options:0];NSDictionary *parsed=LabParse(wire);id expected=[vector objectForKey:@"expected"];
  if(expected==NSNull.null){if(parsed){fprintf(stderr,"accepted invalid vector %d\n",count);return 1;}}
  else {if(!parsed||![parsed isEqual:expected]){fprintf(stderr,"decode mismatch vector %d: %s\n",count,LabJSON(parsed).UTF8String);return 1;}NSData *encoded=LabFrame([[parsed objectForKey:@"cmd"]intValue],[[parsed objectForKey:@"seq"]intValue],[[parsed objectForKey:@"opcode"]intValue],[parsed objectForKey:@"payload"]==NSNull.null?nil:[parsed objectForKey:@"payload"]);if(![LabParse(encoded)isEqual:expected]){fprintf(stderr,"roundtrip mismatch %d\n",count);return 1;}}
  count++;
 }

 // MAX may return a string or nested error. No arbitrary response enters diagnostics.
 for(NSDictionary *failure in @[@{@"error":@"captcha.validation-failed"},@{@"error":@{@"code":@"captcha.validation-failed"}}]){
  if(![LabReplyError(3,17,failure)isEqual:@"captcha.validation-failed"])return 1;
  if(![LabReplyError(1,17,failure)isEqual:@"captcha.validation-failed"])return 1;
 }
 if(LabReplyError(1,17,@{@"token":@"synthetic"})||LabReplyError(1,224,@{@"link":@"synthetic"}))return 1;
 if(![LabReplyError(3,17,@{@"error":@"synthetic-secret"})isEqual:@"max_request_failed"])return 1;
 if(![LabReplyError(3,18,@{@"error":@"auth.code-invalid"})isEqual:@"auth.code-invalid"])return 1;
 if(![LabReplyError(3,115,@{@"error":@{@"code":@"password2fa.wrong"}})isEqual:@"password2fa.wrong"])return 1;
 printf("Phone refusal classification passed\n");
 // Handshake success followed by an op19 refusal is not a network error.
 for(NSNumber *op in @[@6,@17,@18,@19,@115,@224,@288,@289,@291])
  if(!LabReplyError(1,op.intValue,@{@"status":@"failed"}))return 1;
 for(NSString *reason in @[@"login.token",@"login.blocked",@"login.flood",@"user.not.found",@"service.unavailable",@"error.limit.violate"]){
  for(id shape in @[reason,@{@"code":reason}]){
   NSDictionary *reply=[LabParse(LabFrame(3,2,19,@{@"error":shape}))objectForKey:@"payload"];
   if(LabReplyError(1,6,@{})||![LabReplyError(3,19,reply)isEqual:reason]||
      ![LabReplyError(1,19,reply)isEqual:reason]||![LabSafeError(reason)isEqual:reason]||
      !LabSessionMessage(reason).length||[LabSessionMessage(reason) containsString:@"Нет соединения"])return 1;
  }
 }
 if(![LabReplyError(3,19,@{@"code":@"login.token"})isEqual:@"login.token"]||
    ![LabReplyError(3,19,@{@"error":@"synthetic-private"})isEqual:@"max_login_rejected"]||
    ![LabReplyError(1,19,@{@"status":@"failed"})isEqual:@"max_login_rejected"]||
    ![LabSafeError(@"synthetic-private")isEqual:@"unclassified_error"])return 1;
 NSMutableDictionary *blank=[NSMutableDictionary dictionaryWithObject:@"device" forKey:@"deviceId"];
 NSMutableDictionary *first=LabSessionRecord(blank,@"initial",@{@"token":@"first"},nil,YES);
 if(![[first objectForKey:@"token"]isEqual:@"first"]||[blank objectForKey:@"token"])return 1;
 if(![[LabSessionRecord(blank,@"initial",@{},nil,YES)objectForKey:@"token"]isEqual:@"initial"])return 1;
 [first setObject:@{@"secure":@"synthetic"} forKey:@"storage"];
 [first setObject:@(YES) forKey:@"bioToken"];
 NSString *binding=@"synthetic-item";
 NSMutableDictionary *second=LabSessionRecord(first,@"first",@{@"token":@"second"},binding,NO);
 if(![[first objectForKey:@"token"]isEqual:@"first"]||![[second objectForKey:@"token"]isEqual:@"second"]||
    ![[second objectForKey:@"loginBinding"]isEqual:binding])return 1;
 for(NSString *key in @[@"storage",@"bioToken",@"deviceId"])
  if(![[first objectForKey:key]isEqual:[second objectForKey:key]])return 1;
 if(LabSessionRecord(second,@"second",@{},binding,NO)!=second||
    LabSessionRecord(second,@"second",@{@"token":@"second"},binding,NO)!=second)return 1;
 if(LabSessionRecord(second,@"first",@{@"token":@"stale"},binding,NO)||
    LabSessionRecord(second,@"fresh",@{},nil,YES)||LabSessionRecord(blank,@"first",@{},binding,NO))return 1;
 for(id invalid in @[NSNull.null,@[],@{@"token":NSNull.null},@{@"token":@"x y"},@{@"token":@1},@{@"token":@""},
                     @{@"token":@"third",@"status":@"failed"},@{@"error":@"login.token",@"token":@"third"}])
  if(LabSessionRecord(second,@"second",invalid,binding,NO))return 1;
 if(![[second objectForKey:@"token"]isEqual:@"second"])return 1;
 printf("Login rejection classification, token rotation, stale replies and ID binding passed\n");
 // Inspect both return channels without modifying or logging signed payloads.
 NSString *raw=@"auth_date=100&start_param=ERROR_PHONE_MISMATCH&hash=synthetic%2Btest";
 NSURLQueryItem *item=[NSURLQueryItem queryItemWithName:@"WebAppData" value:raw];
 NSDictionary *launch=LabLaunchAuthorization(@[item],nil);
 if(![[launch objectForKey:@"error"]isEqual:@"ERROR_PHONE_MISMATCH"]||![[launch objectForKey:@"data"]isEqual:raw])do {fprintf(stderr,"policy regression at %d\n",__LINE__);return 1;} while(0);
 NSURLQueryItem *ordinary=[NSURLQueryItem queryItemWithName:@"WebAppData" value:@"hash=synthetic"];
 if(![[LabLaunchAuthorization(@[ordinary],@"ERROR_ACCESS_DENIED")objectForKey:@"error"]isEqual:@"ERROR_ACCESS_DENIED"])do {fprintf(stderr,"policy regression at %d\n",__LINE__);return 1;} while(0);
 if(!LabLaunchAuthorization(@[ordinary],nil)||LabLaunchAuthorization(@[item,item],nil)||LabLaunchAuthorization(@[],nil))do {fprintf(stderr,"policy regression at %d\n",__LINE__);return 1;} while(0);
 for(NSString *bad in @[@"",@"hash=synthetic\ninvalid",@"start_param=a&start_param=b",@"hash=%ZZ",@"hash=%",@"hash=%8",@"hash=%%22",@"status"]){
  if(LabLaunchAuthorization(@[[NSURLQueryItem queryItemWithName:@"WebAppData" value:bad]],nil))do {fprintf(stderr,"policy regression at %d\n",__LINE__);return 1;} while(0);
 }
 NSString *unknownError=[[@"{\"guError\":\"new-server-condition\"}" dataUsingEncoding:NSUTF8StringEncoding]base64EncodedStringWithOptions:0];
 if(![LabBusinessError(unknownError)isEqual:@"ERROR_UNKNOWN"])do {fprintf(stderr,"policy regression at %d\n",__LINE__);return 1;} while(0);
 uint8_t duplicate[]={10,1,0,2,0,19,0,0,0,7,0x82,0xa1,0x78,1,0xa1,0x78,2};
 if(LabParse([NSData dataWithBytes:duplicate length:sizeof(duplicate)]))do {fprintf(stderr,"policy regression at %d\n",__LINE__);return 1;} while(0);
 if(LabQRParameters(@{@"qrLink":@"https://max.ru/:auth/synthetic",@"trackId":@"synthetic",@"ttl":@(YES)}))do {fprintf(stderr,"policy regression at %d\n",__LINE__);return 1;} while(0);

 // Missing false is a normal pending status in the official web QR flow.
 NSArray *waiting=@[@{@"status":@{}},@{@"status":@{@"ttl":@118000}},@{@"status":@{@"loginAvailable":@(NO)}},@{@"status":@{@"loginAvailable":@0}}];
 NSArray *unknown=@[NSNull.null,@{},@[],@{@"status":NSNull.null},@{@"status":@"waiting"},@{@"loginAvailable":@(YES)},@{@"status":@{@"loginAvailable":NSNull.null}},@{@"status":@{@"loginAvailable":@"true"}},@{@"status":@{@"loginAvailable":@"1"}},@{@"status":@{@"loginAvailable":@2}},@{@"status":@{@"loginAvailable":@-1}},@{@"status":@{@"loginAvailable":@1.5}},@{@"status":@{@"loginAvailable":@[]}},@{@"error":@"synthetic-secret",@"status":@{@"loginAvailable":@(YES)}}];
 NSArray *confirmed=@[@{@"status":@{@"loginAvailable":@(YES)}},@{@"status":@{@"loginAvailable":@1}}];
 int qrChecks=0;LabQRLoginFlow flow={0};uint64_t revision=LabQRStart(&flow);if(!LabQRCreated(&flow,revision,77,100,120))return 1;
 for(NSUInteger group=0;group<3;group++){NSArray *cases=group==0?waiting:group==1?unknown:confirmed;for(id payload in cases){
  id wirePayload=[LabParse(LabFrame(1,3,289,payload))objectForKey:@"payload"];NSString *state=LabQRConfirmationState(wirePayload);NSString *expected=group==0?@"waiting":group==1?@"unsupported":@"confirmed";if(![state isEqual:expected]){fprintf(stderr,"QR state mismatch %d\n",qrChecks);return 1;}
  if(group==2&&flow.phase==LabQRCompleting){revision=LabQRStart(&flow);if(!LabQRCreated(&flow,revision,77,100,120))return 1;}
  if(LabQRBeginCheck(&flow,102,77)!=LabQRPoll)return 1;
  LabQRAction action=LabQRChecked(&flow,revision,77,77,102.1,1,[state isEqual:@"confirmed"]);if(action!=(group==2?LabQRFinish:LabQRNoAction)||flow.phase!=(group==2?LabQRCompleting:LabQRWaiting))return 1;qrChecks++;
 }}
 // Four successful, still-unconfirmed replies from the owner's report must not reset QR.
 revision=LabQRStart(&flow);if(!LabQRCreated(&flow,revision,77,100,120))return 1;
 double returns[]={116,125,139,147};for(int i=0;i<4;i++){if(LabQRBeginCheck(&flow,returns[i],77)!=LabQRPoll)return 1;id payload=[LabParse(LabFrame(1,i+1,289,@{@"status":@{@"ttl":@100000}}))objectForKey:@"payload"];if(LabQRChecked(&flow,revision,77,77,returns[i]+.02,1,[LabQRConfirmationState(payload)isEqual:@"confirmed"])!=LabQRNoAction||flow.phase!=LabQRWaiting)return 1;qrChecks++;}
 if(LabQRBeginCheck(&flow,150,77)!=LabQRPoll||LabQRChecked(&flow,revision,77,77,150.1,0,1)!=LabQRRecover||flow.reason!=LabQRRejected)return 1;qrChecks++;
 printf("QR confirmation: %d wire/parser/flow scenarios passed\n",qrChecks);


 for(NSString *url in @[@"https://ext-api.max.ru/v3.1/digital-id/delete-profile",@"https://ext-api2.max.ru/v4/digital-id/delete-profile?synthetic=secret",@"https://ext-api.max.ru/v3.1/digital-id/%64elete-profile"]){if(!LabProfileDeleteNeedsConfirmation(url,@"DELETE")||LabProfileDeleteNeedsConfirmation(url,@"GET")){fprintf(stderr,"delete consent endpoint missed\n");return 1;}}
 for(NSString *url in @[@"https://digital-id.max.ru/v3.1/digital-id/delete-profile",@"https://evil.test/v3.1/digital-id/delete-profile",@"http://ext-api.max.ru/v3.1/digital-id/delete-profile",@"https://ext-api.max.ru/v3.1/digital-id/delete-profile-extra",@"https://ext-api.max.ru/v3.1/digital-id/user-qr",@"https://u@ext-api.max.ru/v3.1/digital-id/delete-profile"]){if(LabProfileDeleteNeedsConfirmation(url,@"DELETE"))return 1;}
 printf("Profile deletion endpoint policy passed\n");

 // Opaque extension data must not discard an otherwise valid LOGIN reply. It is
 // retained without inventing a meaning; expected auth fields still require strings.
 uint8_t extension[]={10,1,0,2,0,19,0,0,0,3,0xd4,7,42};id opaque=[LabParse([NSData dataWithBytes:extension length:sizeof(extension)])objectForKey:@"payload"];if(![[opaque objectForKey:@"type"]isEqual:@7]||[[opaque objectForKey:@"data"]length]!=1)return 1;
 NSDictionary *diagnostic=nil;uint8_t badKey[]={10,1,0,2,0,19,0,0,0,3,0x81,0xc0,0xc0};if(LabParseDetailed([NSData dataWithBytes:badKey length:sizeof(badKey)],&diagnostic)||![[diagnostic objectForKey:@"reason"]isEqual:@"map_key_type"]||![[diagnostic objectForKey:@"opcode"]isEqual:@19])return 1;
 if(![LabSafeError(@"max_timeout")isEqual:@"max_timeout"]||![LabSafeError(@"secret-token")isEqual:@"unclassified_error"])return 1;
 for(NSString *path in @[@"/:auth",@"/:auth/synthetic"]){NSDictionary *q=LabQRParameters(@{@"qrLink":[@"https://max.ru"stringByAppendingString:path],@"trackId":@"synthetic",@"ttl":@120000,@"pollingInterval":@5000});if(!q||![[q objectForKey:@"ttl"]isEqual:@120]||![[q objectForKey:@"interval"]isEqual:@5])return 1;}
 for(NSString *url in @[@"https://evil.test/:auth/a",@"https://max.ru/:authentication",@"http://max.ru/:auth/a",@"https://u@max.ru/:auth/a",@"https://max.ru:443/:auth/a",@"https://max.ru/:auth/a#secret"]){if(LabQRParameters(@{@"qrLink":url,@"trackId":@"synthetic",@"ttl":@120000}))return 1;}
 if(LabQRParameters(@{@"qrLink":@"https://max.ru/:auth/a",@"trackId":@"synthetic",@"ttl":@"120000"}))return 1;
 for(NSUInteger i=0;i<3000;i++){@autoreleasepool{uint8_t bytes[128];NSUInteger n=arc4random_uniform(128);for(NSUInteger j=0;j<n;j++)bytes[j]=arc4random_uniform(256);LabParse([NSData dataWithBytes:bytes length:n]);}}
 if(!LabCallback([NSURL URLWithString:@"max://max.ru/:current?externalCallback=1&code=synthetic"],NO)||LabCallback([NSURL URLWithString:@"max://evil.test/?externalCallback=1"],NO)||LabCallback([NSURL URLWithString:@"max://max.ru/?externalCallback=1&type=4&code=synthetic&state=other"],YES)==NO)return 1;
 NSString *shape=LabJSON(LabLinkShape([NSURL URLWithString:@"max://max.ru/:current?externalCallback=1&code=secret-code&state=secret-state"]));if([shape containsString:@"secret-code"]||[shape containsString:@"secret-state"])return 1;
 // Confirmed-photo callbacks carry signed data, not just the short ESIA code.
 // Exercise the 0.4.1 cutoff and a near-budget payload without real photo data.
 for(NSNumber *size in @[@20001,@262144,@3145728]){@autoreleasepool{NSString *payload=[@"synthetic"stringByPaddingToLength:size.unsignedIntegerValue withString:@"x" startingAtIndex:0];NSURL *large=[NSURL URLWithString:[@"max://max.ru/:current?externalCallback=1&type=4&code="stringByAppendingString:payload]];if(!LabCallback(large,NO)||LabCallback(large,YES))return 1;NSDictionary *summary=LabLinkShape(large);if(![[summary objectForKey:@"overLegacyLimit"]boolValue]||[[summary objectForKey:@"urlLength"]unsignedIntegerValue]!=large.absoluteString.length||[LabJSON(summary)containsString:@"synthetic"])return 1;NSDictionary *packet=LabParse(LabFrame(0,1,105,@{@"url":large.absoluteString}));if(![[[packet objectForKey:@"payload"]objectForKey:@"url"]isEqual:large.absoluteString])return 1;NSDictionary *response=LabParse(LabFrame(1,1,105,@{@"response":@{@"botId":@8250447,@"startParam":payload}}));NSDictionary *launch=LabCallbackLaunch([response objectForKey:@"payload"]);if(![[launch objectForKey:@"startParam"]isEqual:payload])return 1;}}
 NSString *oversize=[@"x"stringByPaddingToLength:4*1024*1024 withString:@"x" startingAtIndex:0];NSURL *huge=[NSURL URLWithString:[@"max://max.ru/?externalCallback=1&code="stringByAppendingString:oversize]];if(LabCallback(huge,NO)||![[LabLinkShape(huge)objectForKey:@"status"]isEqual:@"over_budget"])return 1;
 if(LabCallback([NSURL URLWithString:@"max://max.ru/?externalCallback=1&code=a&code=b"],NO))return 1;
 if(LabCallbackLaunch(@{@"botId":@"8250447bad",@"startParam":@"synthetic"})||LabCallbackLaunch(@{@"botId":@1,@"startParam":@"synthetic"})||LabCallbackLaunch(@{@"botId":@8250447,@"startParam":@(YES)})||!LabCallbackLaunch(@{@"data":@{@"bot_id":@"8250447",@"start_param":@"synthetic"}}))return 1;
 NSString *many=[@"max://max.ru/?externalCallback=1"stringByAppendingString:[@"&a=1"stringByPaddingToLength:400 withString:@"&a=1" startingAtIndex:0]];if(LabCallback([NSURL URLWithString:many],NO))return 1;
 if(!LabAppLink([NSURL URLWithString:@"max://max.ru/synthetic_bot?startapp=synthetic"])||LabAppLink([NSURL URLWithString:@"max://evil.test/bot?startapp=synthetic"])||LabAppLink([NSURL URLWithString:@"max://max.ru/bot?startapp=a&startApp=b"]))return 1;
 for(NSString *allowed in @[@"https://ext-api.max.ru/v3.1/digital-id/security-status",@"https://ext-api2.max.ru/digital-id-verify-photo",@"https://ep.oneme.ru/api/esia/v2/status?sig=synthetic",@"https://digital-id.max.ru/api/esia/v2/create-esia-link"]){if(!LabAllowedAPI(allowed)){fprintf(stderr,"API allow failed\n");return 1;}}
 for(NSString *denied in @[@"http://ext-api.max.ru/v3/digital-id/x",@"https://ext-api.max.ru.evil.test/v3/digital-id/x",@"https://user@ext-api.max.ru/v3/digital-id/x",@"https://ext-api.max.ru:443/v3/digital-id/x",@"https://ext-api.max.ru/v3/digital-id/x#secret",@"https://ep.oneme.ru/v3/digital-id/x",@"https://ext-api.max.ru/digital-id-verify-photo-extra",@"https://ext-api.max.ru/api/esia/v2/../../private",@"https://ext-api.max.ru/api/esia/v2/%2e%2e/private",@"https://ext-api.max.ru/api/esia/v2/a%5cb",@"https://ext-api.max.ru/api/esia/v2/a%00b"]){if(LabAllowedAPI(denied)){fprintf(stderr,"API deny failed: %s\n",denied.UTF8String);return 1;}}
 printf("native protocol: %d golden/malformed vectors, 3000 random malformed inputs, strict/photo callback, API allowlist and redaction passed\n",count);return 0;
}}
