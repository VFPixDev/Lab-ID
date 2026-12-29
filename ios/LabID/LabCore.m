#import "LabCore.h"
#import "LabPolicy.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonCrypto.h>
static void Main(void(^block)(void)){dispatch_async(dispatch_get_main_queue(),block);}
typedef void (^HTTPReply)(NSData *,NSHTTPURLResponse *,NSError *);
@interface LabFetch : NSObject
@property(nonatomic,strong) NSMutableData *data;
@property(nonatomic,strong) NSHTTPURLResponse *response;
@property(nonatomic,copy) HTTPReply done;
@property(nonatomic) BOOL failed;
@end
@implementation LabFetch
@end
static NSDictionary *Query(NSString *name){return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:NSBundle.mainBundle.bundleIdentifier?:@"ru.pixdev.labid",(__bridge id)kSecAttrAccount:name};}
static NSData *KeyRead(NSString *name,LAContext *context,OSStatus *result){NSMutableDictionary *q=[Query(name)mutableCopy];q[(__bridge id)kSecReturnData]=@YES;if(context)q[(__bridge id)kSecUseAuthenticationContext]=context;else {LAContext *silent=LAContext.new;silent.interactionNotAllowed=YES;q[(__bridge id)kSecUseAuthenticationContext]=silent;}CFTypeRef v=NULL;OSStatus s=SecItemCopyMatching((__bridge CFDictionaryRef)q,&v);if(result)*result=s;return s==errSecSuccess?CFBridgingRelease(v):nil;}
static BOOL KeyWrite(NSString *name,NSData *data,BOOL biometry,LAContext *context){NSMutableDictionary *q=[Query(name)mutableCopy];if(context)q[(__bridge id)kSecUseAuthenticationContext]=context;NSMutableDictionary *a=[@{(__bridge id)kSecValueData:data}mutableCopy];if(biometry){SecAccessControlRef acl=SecAccessControlCreateWithFlags(NULL,kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,kSecAccessControlBiometryCurrentSet,NULL);if(!acl)return NO;a[(__bridge id)kSecAttrAccessControl]=CFBridgingRelease(acl);}else a[(__bridge id)kSecAttrAccessible]=(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;OSStatus s=SecItemUpdate((__bridge CFDictionaryRef)q,(__bridge CFDictionaryRef)a);if(s==errSecItemNotFound){[q addEntriesFromDictionary:a];s=SecItemAdd((__bridge CFDictionaryRef)q,NULL);}return s==errSecSuccess;}
static BOOL KeyDelete(NSString *name){
 OSStatus status=SecItemDelete((__bridge CFDictionaryRef)Query(name));
 return status==errSecSuccess||status==errSecItemNotFound;
}
static NSURL *RecordURL(void){NSURL *dir=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;dir=[dir URLByAppendingPathComponent:@"LabID" isDirectory:YES];[NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:@{NSFileProtectionKey:NSFileProtectionComplete} error:nil];[dir setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];return [dir URLByAppendingPathComponent:@"record.dat"];}
static NSData *Crypt(NSData *data,NSData *key,const void *iv,CCOperation operation){NSMutableData *out=[NSMutableData dataWithLength:data.length+kCCBlockSizeAES128];size_t size=0;CCCryptorStatus s=CCCrypt(operation,kCCAlgorithmAES,kCCOptionPKCS7Padding,key.bytes,32,iv,data.bytes,data.length,out.mutableBytes,out.length,&size);if(s!=kCCSuccess)return nil;[out setLength:size];return out;}
static NSData *MAC(NSData *data,NSData *key){uint8_t bytes[32];CCHmac(kCCHmacAlgSHA256,(const uint8_t*)key.bytes+32,32,data.bytes,data.length,bytes);return [NSData dataWithBytes:bytes length:32];}
static BOOL Equal(NSData *a,NSData *b){if(a.length!=b.length)return NO;const uint8_t *x=a.bytes,*y=b.bytes;uint8_t diff=0;for(NSUInteger i=0;i<a.length;i++)diff|=x[i]^y[i];return diff==0;}
static BOOL Save(NSDictionary *record){NSData *json=[NSJSONSerialization dataWithJSONObject:record options:0 error:nil];if(!json||json.length>8*1024*1024)return NO;OSStatus status;NSData *key=KeyRead(@"record-key",nil,&status);if(!key){if(status!=errSecItemNotFound)return NO;uint8_t k[64];if(SecRandomCopyBytes(kSecRandomDefault,64,k)!=errSecSuccess)return NO;key=[NSData dataWithBytes:k length:64];if(!KeyWrite(@"record-key",key,NO,nil))return NO;}if(key.length!=64)return NO;uint8_t iv[16];if(SecRandomCopyBytes(kSecRandomDefault,16,iv)!=errSecSuccess)return NO;NSData *encrypted=Crypt(json,key,iv,kCCEncrypt);if(!encrypted)return NO;NSMutableData *out=[NSMutableData dataWithBytes:iv length:16];[out appendData:encrypted];[out appendData:MAC(out,key)];return [out writeToURL:RecordURL() options:NSDataWritingAtomic|NSDataWritingFileProtectionComplete error:nil];}
static NSMutableDictionary *Load(BOOL *missing){
 NSError *error=nil;
 NSData *file=[NSData dataWithContentsOfURL:RecordURL() options:0 error:&error];
 *missing=!file&&[error.domain isEqual:NSCocoaErrorDomain]&&error.code==NSFileReadNoSuchFileError;
 if(!file)return nil;
 NSData *key=KeyRead(@"record-key",nil,NULL);if(!key||key.length!=64||file.length<64||file.length>9*1024*1024)return nil;NSData *data=[file subdataWithRange:NSMakeRange(0,file.length-32)],*tag=[file subdataWithRange:NSMakeRange(file.length-32,32)];if(!Equal(MAC(data,key),tag))return nil;NSData *decoded=Crypt([data subdataWithRange:NSMakeRange(16,data.length-16)],key,data.bytes,kCCDecrypt);id v=decoded?[NSJSONSerialization JSONObjectWithData:decoded options:NSJSONReadingMutableContainers error:nil]:nil;return [v isKindOfClass:NSMutableDictionary.class]?v:nil;}
@interface LabCore () <NSURLSessionDataDelegate>
@property(nonatomic,strong) NSMutableDictionary<NSNumber *,LabFetch *> *fetches;
@property(nonatomic,strong) NSURLSession *session;
@property(nonatomic,strong) NSURLSessionWebSocketTask *socket;
@property(nonatomic,strong) NSMutableDictionary *pending;
@property(nonatomic,strong) NSMutableArray *connectWaiters;
@property(nonatomic,strong) NSTimer *ping;
@property(nonatomic) BOOL ready;
@property(nonatomic) BOOL callbackBusy;
@property(nonatomic) NSUInteger externalRevision;
@property(nonatomic) BOOL biometricBusy;
@property(nonatomic,copy) void (^pendingPrompt)(BOOL);
@property(nonatomic) int sequence;
@property(nonatomic) NSTimeInterval writeIssued,unlockIssued;
@property(nonatomic,strong) LAContext *offeredUnlock;
@property(nonatomic,copy) NSString *unlockAccount;
@property(nonatomic) int writes;
@property(nonatomic) BOOL writeClearAllowed;
@property(nonatomic,strong) LAContext *writeContext;
@property(nonatomic) BOOL storeBlocked;
@property(nonatomic) NSUInteger authorizationGeneration;
@property(nonatomic,strong) LAContext *authenticationContext;
- (void)disconnect:(NSString *)reason;
@property(nonatomic) NSTimeInterval lastReceived;
@property(nonatomic) NSUInteger connectionGeneration,probeGeneration;
@property(nonatomic) BOOL probesSuspended;
@property(nonatomic,strong) NSISO8601DateFormatter *eventClock;
@end
@implementation LabCore
- (instancetype)init{if((self=[super init])){BOOL missing=NO;self.record=Load(&missing);self.storeBlocked=!missing&&!self.record;self.events=[NSMutableArray array];self.eventClock=[NSISO8601DateFormatter new];self.pending=[NSMutableDictionary dictionary];if(!self.record){self.record=[@{@"deviceId":NSUUID.UUID.UUIDString.lowercaseString,@"correlation":NSUUID.UUID.UUIDString,@"storage":[NSMutableDictionary dictionary]}mutableCopy];if(!self.storeBlocked&&!Save(self.record))self.storeBlocked=YES;}if([self.record[@"photoExpires"]isKindOfClass:NSNumber.class])self.photoUntil=[NSDate dateWithTimeIntervalSince1970:[self.record[@"photoExpires"]doubleValue]];if([self.record[@"esiaState"]isKindOfClass:NSString.class]&&[self.record[@"esiaExpires"]isKindOfClass:NSNumber.class]){self.pendingState=self.record[@"esiaState"];self.pendingStateUntil=[NSDate dateWithTimeIntervalSince1970:[self.record[@"esiaExpires"]doubleValue]];}NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;config.timeoutIntervalForRequest=25;config.timeoutIntervalForResource=30;
 config.URLCache=nil;config.requestCachePolicy=NSURLRequestReloadIgnoringLocalCacheData;
 config.HTTPCookieStorage=nil;config.HTTPShouldSetCookies=NO;config.URLCredentialStorage=nil;
 self.fetches=[NSMutableDictionary dictionary];
 self.session=[NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:NSOperationQueue.mainQueue];}return self;}
- (BOOL)hasLogin{return [self.record[@"token"]isKindOfClass:NSString.class]&&[self.record[@"token"]length]>0;}
- (void)log:(NSString *)event fields:(NSDictionary *)fields{NSDictionary *entry=@{@"time":[self.eventClock stringFromDate:NSDate.date],@"event":event,@"correlationId":self.record[@"correlation"]?:@"native",@"details":fields?:@{}};[self.events addObject:entry];if(self.events.count>1000)[self.events removeObjectAtIndex:0];}
- (void)connect:(LabReply)reply{if(!self.session){reply(nil,@"max_disconnected");return;}if(self.storeBlocked){reply(nil,@"storage_failed");return;}if(self.ready){if(NSProcessInfo.processInfo.systemUptime-self.lastReceived>25){[self log:@"max.stale_socket" fields:@{}];[self close];}else{reply(@YES,nil);return;}}if(self.connectWaiters){[self.connectWaiters addObject:[reply copy]];return;}self.connectWaiters=[NSMutableArray arrayWithObject:[reply copy]];NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"wss://api.oneme.ru/websocket"]];[r setValue:@"https://web.max.ru" forHTTPHeaderField:@"Origin"];self.connectionGeneration++;self.socket=[self.session webSocketTaskWithRequest:r];self.socket.maximumMessageSize=8*1024*1024;[self.socket resume];[self receive:self.socket];
 NSDictionary *agent=@{@"deviceType":@"WEB",@"pushDeviceType":@"WEBPUSH",@"locale":@"ru",@"deviceLocale":@"ru",@"osVersion":self.record[@"osVersion"]?:@"iOS",@"deviceName":@"Lab ID",@"headerUserAgent":self.record[@"userAgent"]?:@"Lab ID",@"isPwa":@YES,@"appVersion":@"26.12.10",@"screen":self.screenDescription?:@"",@"timezone":NSTimeZone.localTimeZone.name};
 [self request:6 payload:@{@"deviceId":self.record[@"deviceId"],@"userAgent":agent} reply:^(id v,NSString *e){if(e){[self finishConnect:e];return;}if([self hasLogin])[self resumeWithChatCount:0 reply:^(id value,NSString *error){[self finishConnect:error];}];else [self finishConnect:nil];}];}
- (void)resolvePrompt:(BOOL)active {
 void (^pending)(BOOL)=self.pendingPrompt;
 self.pendingPrompt=nil;
 if(pending)pending(active);
}
- (void)setTransportActive:(BOOL)active {
 if(self.probesSuspended==!active)return;
 self.probesSuspended=!active;self.probeGeneration++;
 if(active)[self resolvePrompt:YES];
}
- (void)probeSocket{
 NSURLSessionWebSocketTask *task=self.socket;if(!self.ready||!task||self.probesSuspended)return;
 NSUInteger generation=++self.probeGeneration;NSTimeInterval started=NSProcessInfo.processInfo.systemUptime;__block BOOL finished=NO;
 [task sendPingWithPongReceiveHandler:^(NSError *error){Main(^{if(finished||self.socket!=task||self.probeGeneration!=generation||self.probesSuspended)return;finished=YES;if(error){if(self.lastReceived>started){[self log:@"max.ping_progress" fields:@{}];return;}[self log:@"max.ping_failed" fields:@{}];[self close];}else self.lastReceived=NSProcessInfo.processInfo.systemUptime;});}];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{if(finished||self.socket!=task||self.probeGeneration!=generation||self.probesSuspended)return;finished=YES;if(self.lastReceived>started){[self log:@"max.ping_progress" fields:@{}];return;}[self log:@"max.ping_timeout" fields:@{}];[self close];});
}
- (NSDictionary *)loginPayload:(NSString *)token{return @{@"token":token,@"chatsCount":@0,@"interactive":@NO,@"chatsSync":@0,@"contactsSync":@0,@"presenceSync":@-1,@"draftsSync":@-1};}
- (NSString *)loginBinding{return [self hasLogin]?[self biometryKey]:nil;}
- (NSString *)saveLoginReply:(id)payload sent:(NSString *)sent fresh:(BOOL)fresh {
 NSMutableDictionary *next=LabSessionRecord(self.record,sent,payload,self.loginBinding,fresh);
 if(!next)return @"invalid_login_reply";
 if(next==self.record)return nil;
 if(!Save(next))return @"storage_failed";
 self.record=next;
 [self log:@"max.login_saved" fields:@{@"fresh":@(fresh),@"rotated":@(![sent isEqual:next[@"token"]])}];
 return nil;
}
- (void)resumeWithChatCount:(NSUInteger)count reply:(LabReply)reply {
 NSString *sent=self.record[@"token"];
 if(![self hasLogin]){reply(nil,@"login_required");return;}
 NSMutableDictionary *payload=[[self loginPayload:sent]mutableCopy];
 payload[@"chatsCount"]=@(count);
 NSUInteger generation=self.connectionGeneration;
 [self request:19 payload:payload reply:^(id value,NSString *failure){
  if(failure){reply(nil,failure);return;}
  if(!self.socket||generation!=self.connectionGeneration||![sent isEqual:self.record[@"token"]]){
   reply(nil,@"native_auth_connection_changed");return;
  }
  NSString *error=[self saveLoginReply:value sent:sent fresh:NO];
  if(error)[self log:@"max.login_save_failed" fields:@{@"reason":LabSafeError(error)}];
  reply(error?nil:value,error);
 }];
}
- (void)loadLoginDialogs:(LabReply)reply{[self resumeWithChatCount:50 reply:reply];}
- (void)finishConnect:(NSString *)error{NSArray *waiters=[self.connectWaiters copy];self.connectWaiters=nil;self.ready=!error;if(!error)self.lastReceived=NSProcessInfo.processInfo.systemUptime;if(error)[self close];else{[self log:@"max.connected" fields:@{@"deviceName":@"Lab ID"}];[self.ping invalidate];__weak typeof(self) weak=self;self.ping=[NSTimer scheduledTimerWithTimeInterval:20 repeats:YES block:^(NSTimer *timer){[weak probeSocket];}];}for(LabReply callback in waiters)callback(error?nil:@YES,error);}
- (NSUInteger)activeConnectionID{return self.ready&&self.socket?self.connectionGeneration:0;}
- (void)request:(int)opcode payload:(id)payload onConnection:(NSUInteger)connection reply:(LabReply)reply{if(!connection||connection!=self.activeConnectionID){reply(nil,@"native_auth_connection_changed");return;}[self request:opcode payload:payload reply:^(id value,NSString *error){if(error&&connection==self.activeConnectionID&&[@[@"max_timeout",@"max_send_failed",@"max_connection_failed",@"max_disconnected",@"max_not_connected"]containsObject:error])[self close];reply(value,error);}];}
- (void)request:(int)opcode payload:(id)payload reply:(LabReply)reply{if(!self.socket){reply(nil,@"max_not_connected");return;}if(self.pending.count>=128){reply(nil,@"operation_busy");return;}do{self.sequence=self.sequence>=32760?1:self.sequence+1;}while(self.pending[@(self.sequence)]);NSNumber *seq=@(self.sequence);NSURLSessionWebSocketTask *task=self.socket;NSData *data=LabFrame(0,seq.intValue,opcode,payload);if(!data){reply(nil,@"invalid_frame");return;}self.pending[seq]=@{@"reply":[reply copy],@"opcode":@(opcode),@"task":task,@"start":NSDate.date};[self log:@"max.request" fields:@{@"opcode":@(opcode),@"seq":seq}];[task sendMessage:[[NSURLSessionWebSocketMessage alloc]initWithData:data] completionHandler:^(NSError *error){if(error)Main(^{[self complete:seq task:task value:nil error:@"max_send_failed"];});}];dispatch_after(dispatch_time(DISPATCH_TIME_NOW,25*NSEC_PER_SEC),dispatch_get_main_queue(),^{[self complete:seq task:task value:nil error:@"max_timeout"];});}
- (void)complete:(NSNumber *)seq task:(NSURLSessionWebSocketTask *)task value:(id)value error:(NSString *)error{NSDictionary *p=self.pending[seq];if(!p||p[@"task"]!=task)return;[self.pending removeObjectForKey:seq];[self log:@"max.response" fields:@{@"opcode":p[@"opcode"],@"seq":seq,@"elapsedMs":@((NSUInteger)(-[p[@"start"]timeIntervalSinceNow]*1000)),@"status":error?@"failed":@"success",@"reason":error?LabSafeError(error):@"none"}];LabReply done=p[@"reply"];done(value,error);}
- (void)receive:(NSURLSessionWebSocketTask *)task{[task receiveMessageWithCompletionHandler:^(NSURLSessionWebSocketMessage *message,NSError *error){Main(^{if(self.socket!=task)return;if(error){[self log:@"max.transport_failed" fields:@{@"networkCode":@(error.code)}];[self disconnect:@"max_connection_failed"];return;}self.lastReceived=NSProcessInfo.processInfo.systemUptime;if(message.type!=NSURLSessionWebSocketMessageTypeData){[self disconnect:@"invalid_frame"];return;}NSDictionary *diagnostic=nil;NSDictionary *packet=LabParseDetailed(message.data,&diagnostic);if(!packet){[self log:@"max.invalid_frame" fields:diagnostic];[self disconnect:@"invalid_frame"];return;}int cmd=[packet[@"cmd"]intValue],op=[packet[@"opcode"]intValue];NSNumber *seq=packet[@"seq"];if(cmd==0){if(op==1){NSData *frame=LabFrame(1,seq.intValue,1,nil);[task sendMessage:[[NSURLSessionWebSocketMessage alloc]initWithData:frame] completionHandler:^(NSError *e){}];}}else if([self.pending[seq][@"opcode"]intValue]==op){id value=packet[@"payload"];NSString *code=LabReplyError(cmd,op,value);
 if(op==19&&code)[self log:@"max.login_refused" fields:@{@"command":@(cmd),@"reason":LabSafeError(code),@"restoring":@([self hasLogin])}];
 [self complete:seq task:task value:value error:code];}[self receive:task];});}];}
- (void)close{[self disconnect:@"max_disconnected"];}
- (void)shutdown{NSURLSession *session=self.session;self.session=nil;[self close];[session invalidateAndCancel];}
- (void)disconnect:(NSString *)reason{[self cancelBiometry];self.ready=NO;[self.ping invalidate];self.ping=nil;NSURLSessionWebSocketTask *task=self.socket;self.socket=nil;[task cancelWithCloseCode:NSURLSessionWebSocketCloseCodeGoingAway reason:nil];NSArray *waiters=[self.connectWaiters copy];self.connectWaiters=nil;NSArray *keys=self.pending.allKeys;for(NSNumber *seq in keys)[self complete:seq task:task value:nil error:reason];for(LabReply done in waiters)done(nil,reason);}
- (void)acceptLogin:(id)value reply:(LabReply)reply{[self acceptLogin:value guard:^BOOL{return YES;} reply:reply];}
- (void)acceptLogin:(id)value guard:(BOOL(^)(void))guard reply:(LabReply)reply{if(self.storeBlocked){reply(nil,@"storage_failed");return;}if(!guard||!guard()){reply(nil,@"native_auth_cancelled");return;}if([self hasLogin]){reply(nil,@"already_authenticated");return;}if(![value isKindOfClass:NSDictionary.class]){reply(nil,@"unknown_auth_response");return;}id attrs=[value[@"tokenAttrs"]isKindOfClass:NSDictionary.class]?value[@"tokenAttrs"]:nil;id login=[attrs[@"LOGIN"]isKindOfClass:NSDictionary.class]?attrs[@"LOGIN"]:nil;id token=login[@"token"];if([token isKindOfClass:NSString.class]&&[token length]>0&&[token length]<8192){[self request:19 payload:[self loginPayload:token] reply:^(id v,NSString *error){if(!guard()){reply(nil,@"native_auth_cancelled");return;}if(error){reply(nil,error);return;}if([self hasLogin]){reply(nil,@"already_authenticated");return;}NSString *saveError=[self saveLoginReply:v sent:token fresh:YES];if(saveError){[self close];reply(nil,saveError);return;}reply(@{@"stage":@"done"},nil);}];return;}id challenge=[value[@"passwordChallenge"]isKindOfClass:NSDictionary.class]?value[@"passwordChallenge"][@"trackId"]:nil;if([challenge isKindOfClass:NSString.class]&&[challenge length]&&[challenge length]<2048){reply(@{@"stage":@"password",@"trackId":challenge},nil);return;}reply(nil,@"unknown_auth_response");}
- (void)launch:(NSString *)start reply:(LabReply)reply{[self launch:start retry:YES reply:reply];}
- (void)launch:(NSString *)start retry:(BOOL)retry reply:(LabReply)reply{[self connect:^(id connected,NSString *error){if(error){reply(nil,error);return;}NSMutableDictionary *p=[@{@"botId":@8250447}mutableCopy];if(start.length)p[@"startParam"]=start;NSURLSessionWebSocketTask *launchTask=self.socket;[self request:160 payload:p reply:^(id value,NSString *e){if(e){if(retry&&self.session&&[self hasLogin]&&!self.probesSuspended&&[@[@"max_timeout",@"max_disconnected",@"max_connection_failed",@"max_send_failed",@"max_not_connected"]containsObject:e]){[self log:@"id.launch_retry" fields:@{}];if(self.socket==launchTask)[self close];[self launch:start retry:NO reply:reply];}else reply(nil,e);return;}id raw=[value isKindOfClass:NSDictionary.class]?value[@"url"]:nil;NSURLComponents *url=[raw isKindOfClass:NSString.class]?[NSURLComponents componentsWithString:raw]:nil;if(!url||![url.scheme isEqualToString:@"https"]||![url.host isEqualToString:@"digital-id.max.ru"]||url.user||url.password||url.port){reply(nil,@"unexpected_id_destination");return;}NSURLComponents *params=[NSURLComponents new];params.percentEncodedQuery=url.percentEncodedFragment;NSMutableArray *items=[params.queryItems mutableCopy];
 NSDictionary *authorization=LabLaunchAuthorization(items,start);
 if(!authorization){reply(nil,@"missing_id_authorization");return;}
 self.signedData=authorization[@"data"];[items removeObjectsAtIndexes:[items indexesOfObjectsPassingTest:^BOOL(NSURLQueryItem *q,NSUInteger i,BOOL *stop){return [@[@"WebAppPlatform",@"WebAppDeviceName",@"WebAppVersion"]containsObject:q.name];}]];[items addObjectsFromArray:@[[NSURLQueryItem queryItemWithName:@"WebAppPlatform" value:@"ios"],[NSURLQueryItem queryItemWithName:@"WebAppDeviceName" value:@"Lab ID"],[NSURLQueryItem queryItemWithName:@"WebAppVersion" value:@"26.12.10"]]];params.queryItems=items;url.percentEncodedFragment=params.percentEncodedQuery;self.lastLaunch=url.URL;NSString *business=authorization[@"error"];[self log:@"id.launch" fields:@{@"status":business?@"failed":@"success"}];reply(url.URL,business);}];}];}
// Reuse the ephemeral connection pool across the serial status, authorization
// and QR requests. Per-task buffers never share response data or cookies.
- (void)fetch:(NSURLRequest *)request reply:(HTTPReply)reply {
 if(!self.session||self.fetches.count>=16){
  reply(nil,nil,[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorResourceUnavailable userInfo:nil]);return;
 }
 LabFetch *fetch=LabFetch.new;fetch.data=NSMutableData.data;fetch.done=reply;
 NSURLSessionDataTask *task=[self.session dataTaskWithRequest:request];
 self.fetches[@(task.taskIdentifier)]=fetch;[task resume];
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
 LabFetch *fetch=self.fetches[@(task.taskIdentifier)];
 if(!fetch||![response isKindOfClass:NSHTTPURLResponse.class]||response.expectedContentLength>8*1024*1024){
  fetch.failed=YES;completionHandler(NSURLSessionResponseCancel);return;
 }
 fetch.response=(NSHTTPURLResponse *)response;completionHandler(NSURLSessionResponseAllow);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
 LabFetch *fetch=self.fetches[@(task.taskIdentifier)];
 if(!fetch||fetch.failed||data.length>8*1024*1024-fetch.data.length){fetch.failed=YES;[task cancel];return;}
 [fetch.data appendData:data];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
 NSNumber *key=@(task.taskIdentifier);LabFetch *fetch=self.fetches[key];
 if(!fetch)return; // WebSocket completion is handled by receive:.
 [self.fetches removeObjectForKey:key];
 if((fetch.failed||!fetch.response)&&!error)error=[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotParseResponse userInfo:nil];
 fetch.done(fetch.data,fetch.response,error);
}
- (BOOL)allowedAPI:(NSURL *)url{return LabAllowedAPI(url.absoluteString);}
- (void)api:(NSURL *)url method:(NSString *)method body:(NSString *)body reply:(LabReply)reply{if(![self hasLogin]||!self.signedData){reply(nil,@"login_required");return;}if(![self allowedAPI:url]||![@[@"GET",@"POST",@"DELETE"]containsObject:method]||body.length>1024*1024){reply(nil,@"upstream_address_denied");return;}NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:url];r.HTTPMethod=method;if(body.length)r.HTTPBody=[body dataUsingEncoding:NSUTF8StringEncoding];[r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];[r setValue:[@"#WebAppData="stringByAppendingString:self.signedData] forHTTPHeaderField:@"Authorization"];[r setValue:@"https://digital-id.max.ru" forHTTPHeaderField:@"Origin"];[r setValue:@"https://digital-id.max.ru/" forHTTPHeaderField:@"Referer"];[r setValue:self.record[@"userAgent"]?:@"Lab ID" forHTTPHeaderField:@"User-Agent"];NSSet *operations=[NSSet setWithArray:@[@"digital-id-verify-photo",@"verify-photo",@"security-status",@"config",@"authorization",@"generate-qr",@"user-qr",@"create-token",@"create-esia-link",@"delete-profile",@"get-profile"]];NSString *operation=[operations containsObject:url.lastPathComponent]?url.lastPathComponent:@"other";NSString *bound=self.loginBinding;
 BOOL createsLink=[url.path hasSuffix:@"/create-esia-link"];
 if(createsLink&&self.callbackBusy){reply(nil,@"operation_busy");return;}
 NSUInteger revision=createsLink?++self.externalRevision:0;
 NSTimeInterval began=LabElapsedNow();[self log:@"id.request" fields:@{@"method":method,@"operation":operation}];[self fetch:r reply:^(NSData *data,NSHTTPURLResponse *response,NSError *error){Main(^{if(!self.session||![self.loginBinding isEqual:bound]){reply(nil,@"login_required");return;}if(error||data.length>8*1024*1024){[self log:@"id.response" fields:@{@"method":method,@"operation":operation,@"status":@"failed",@"networkCode":@(error.code),@"elapsedMs":@((NSUInteger)(MAX(0,LabElapsedNow()-began)*1000))}];reply(nil,@"network_failed");return;}NSHTTPURLResponse *http=(NSHTTPURLResponse*)response;[self log:@"id.response" fields:@{@"method":method,@"operation":operation,@"httpStatus":@(http.statusCode),@"elapsedMs":@((NSUInteger)((LabElapsedNow()-began)*1000))}];id json=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];id status=[json isKindOfClass:NSDictionary.class]?json[@"status"]:nil;NSSet *statuses=[NSSet setWithArray:@[@"success",@"failed",@"lite_valid",@"full_valid",@"valid",@"not_found",@"invalid"]];if([status isKindOfClass:NSString.class]&&[statuses containsObject:status])[self log:@"id.result" fields:@{@"operation":operation,@"status":status}];// A late link response must not reopen an explicitly cancelled operation,
 // overwrite a newer state or replace an in-progress callback.
 if(createsLink&&(revision!=self.externalRevision||self.callbackBusy)){reply(nil,@"operation_busy");return;}
 if(createsLink&&http.statusCode==200&&[json isKindOfClass:NSDictionary.class]&&[json[@"status"]isEqual:@"success"]){id state=[json[@"data"]isKindOfClass:NSDictionary.class]?json[@"data"][@"state"]:nil;if([state isKindOfClass:NSString.class]&&[state length]>0&&[state length]<=2048){NSDate *until=[NSDate dateWithTimeIntervalSinceNow:1200];
 NSMutableDictionary *next=[self.record mutableCopy];next[@"esiaState"]=state;next[@"esiaExpires"]=@(until.timeIntervalSince1970);
 if(!Save(next)){reply(nil,@"storage_failed");return;}
 self.record=next;self.pendingState=state;self.pendingStateUntil=until;}}reply(@{@"status":@(http.statusCode),@"body":[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]?:@"{}"},nil);});}];}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler{completionHandler(nil);}
- (void)callback:(NSURL *)url reply:(LabReply)reply{[self log:@"native.return_shape" fields:LabLinkShape(url)];BOOL strict=self.pendingState!=nil;if(!LabCallback(url,strict)){if(!strict&&LabAppLink(url)){[self appLink:LabAppLink(url) reply:reply];return;}reply(nil,@"invalid_callback");return;}if(self.callbackBusy){reply(nil,@"operation_busy");return;}if(![self hasLogin]){reply(nil,@"login_required");return;}NSURLComponents *u=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];if(strict){NSString *state=nil;for(NSURLQueryItem *q in u.queryItems)if([q.name isEqual:@"state"])state=q.value;if([self.pendingStateUntil timeIntervalSinceNow]<=0||![state isEqual:self.pendingState]){reply(nil,@"callback_state_mismatch");return;}}else if([self.photoUntil timeIntervalSinceNow]<=0){reply(nil,@"native_photo_not_started");return;}[self log:@"native.callback_validated" fields:@{@"kind":strict?@"documents":@"photo",@"urlLength":@(url.absoluteString.length)}];self.callbackBusy=YES;self.externalRevision++;
 [self connect:^(id v,NSString *e){
 if(e){self.callbackBusy=NO;reply(nil,e);return;}
 NSDate *deadline=strict?self.pendingStateUntil:self.photoUntil;
 if([deadline timeIntervalSinceNow]<=0){self.callbackBusy=NO;reply(nil,strict?@"callback_state_mismatch":@"native_photo_not_started");return;}
 NSMutableDictionary *next=[self.record mutableCopy];[next removeObjectsForKeys:@[@"photoExpires",@"esiaState",@"esiaExpires"]];if(!Save(next)){self.callbackBusy=NO;reply(nil,@"storage_failed");return;}self.record=next;self.photoUntil=nil;self.pendingState=nil;self.pendingStateUntil=nil;[self request:105 payload:@{@"url":url.absoluteString} reply:^(id value,NSString *error){self.callbackBusy=NO;if(error){reply(nil,error);return;}NSDictionary *launch=LabCallbackLaunch(value);if(!launch){reply(nil,@"missing_callback_launch");return;}[self launch:launch[@"startParam"] reply:reply];}];}];}
- (void)appLink:(NSDictionary *)link reply:(LabReply)reply {
 if(self.callbackBusy){reply(nil,@"operation_busy");return;}
 if(![self hasLogin]||[self.photoUntil timeIntervalSinceNow]<=0){reply(nil,@"native_photo_not_started");return;}
 self.callbackBusy=YES;self.externalRevision++;
 [self connect:^(id v,NSString *error){
  if(error){self.callbackBusy=NO;reply(nil,error);return;}
  if([self.photoUntil timeIntervalSinceNow]<=0){self.callbackBusy=NO;reply(nil,@"native_photo_not_started");return;}
  [self request:89 payload:@{@"link":link[@"link"]} reply:^(id value,NSString *failure){
   id user=[value isKindOfClass:NSDictionary.class]&&[value[@"user"]isKindOfClass:NSDictionary.class]?value[@"user"]:nil;
   id contact=[user[@"contact"]isKindOfClass:NSDictionary.class]?user[@"contact"]:nil;
   id identifier=contact[@"id"];
   if([self.photoUntil timeIntervalSinceNow]<=0){self.callbackBusy=NO;reply(nil,@"native_photo_not_started");return;}
   if(failure||![identifier isKindOfClass:NSNumber.class]||![identifier isEqual:@8250447]){self.callbackBusy=NO;reply(nil,failure?:@"unexpected_id_destination");return;}
   NSMutableDictionary *next=[self.record mutableCopy];[next removeObjectForKey:@"photoExpires"];
   if(!Save(next)){self.callbackBusy=NO;reply(nil,@"storage_failed");return;}
   self.record=next;self.photoUntil=nil;self.callbackBusy=NO;
   [self log:@"native.photo_applink" fields:@{@"status":@"resolved"}];
   [self launch:link[@"startParam"] reply:reply];
  }];
 }];
}
- (void)storage:(NSString *)event args:(NSDictionary *)args reply:(LabReply)reply{if(![self hasLogin]){reply(nil,@"login_required");return;}BOOL web=[event containsString:@"Local"];NSString *space=web?@"web":[event containsString:@"Secure"]?@"secure":@"device";NSMutableDictionary *storage=self.record[@"storage"];NSMutableDictionary *bucket=[storage[space]mutableCopy]?:[NSMutableDictionary dictionary];NSString *key=args[@"key"];if(![event hasSuffix:@"Clear"]&&(![key isKindOfClass:NSString.class]||key.length>512||(web&&!LabWebStorageKeyAllowed(key))||[@[@"__proto__",@"constructor",@"prototype"]containsObject:key])){reply(nil,@"invalid_storage_key");return;}if([event hasSuffix:@"GetKey"]){id value=bucket[key];reply(value?@{@"value":value}:@{@"error":@{@"code":[NSString stringWithFormat:@"client.%@_storage_get_key.not_found",space]}},nil);return;}if([event hasSuffix:@"Clear"])[bucket removeAllObjects];else if(args[@"value"]==NSNull.null)[bucket removeObjectForKey:key];else{if(![args[@"value"]isKindOfClass:NSString.class]||[args[@"value"]length]>(web?2*1024*1024:524288)||(!bucket[key]&&bucket.count>=100)){reply(nil,@"invalid_storage_value");return;}bucket[key]=args[@"value"];}id previous=storage[space];storage[space]=bucket;if(!Save(self.record)){if(previous)storage[space]=previous;else[storage removeObjectForKey:space];reply(nil,@"storage_failed");return;}reply(@{},nil);}
- (NSString *)biometryKey {
 NSString *pinned=self.record[@"loginBinding"];
 if([pinned isKindOfClass:NSString.class]&&pinned.length==73&&[pinned hasPrefix:@"id-token:"]&&
    [[pinned substringFromIndex:9] rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location==NSNotFound)return pinned;
 NSData *binding=[[NSString stringWithFormat:@"%@\n%@",self.record[@"deviceId"],self.record[@"token"]?:@""]dataUsingEncoding:NSUTF8StringEncoding];uint8_t digest[CC_SHA256_DIGEST_LENGTH];CC_SHA256(binding.bytes,(CC_LONG)binding.length,digest);NSMutableString *name=[NSMutableString stringWithString:@"id-token:"];for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[name appendFormat:@"%02x",digest[i]];return name;
}
- (NSDictionary *)biometryInfo{LAContext *ctx=LAContext.new;BOOL available=[ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:nil];return @{@"available":@(available),@"accessRequested":@([self.record[@"bioAllowed"]boolValue]),@"accessGranted":@(available&&[self.record[@"bioAllowed"]boolValue]),@"tokenSaved":@([self.record[@"bioToken"]boolValue]),@"deviceId":self.record[@"deviceId"],@"type":ctx.biometryType==LABiometryTypeFaceID?@"face":ctx.biometryType==LABiometryTypeTouchID?@"fingerprint":@"unknown"};}
- (void)clearWriteGrant {
 [self.writeContext invalidate];self.writeContext=nil;self.writes=0;self.writeClearAllowed=NO;
}
- (void)cancelBiometry {
 self.authorizationGeneration++;
 [self.authenticationContext invalidate];self.authenticationContext=nil;self.biometricBusy=NO;
 [self.offeredUnlock invalidate];self.offeredUnlock=nil;self.unlockAccount=nil;
 [self clearWriteGrant];
 [self resolvePrompt:NO];
}
- (void)offerUnlockContext:(LAContext *)context {
 [self cancelBiometry];
 if(!context||![self hasLogin]||![self.record[@"bioToken"]boolValue]||![self.record[@"bioAllowed"]boolValue]){
  [context invalidate];return;
 }
 // Only Security may decide whether the app unlock satisfies biometryCurrentSet.
 // This context may never display another prompt or authorize enrollment.
 context.interactionNotAllowed=YES;
 self.offeredUnlock=context;self.unlockIssued=LabElapsedNow();self.unlockAccount=[self biometryKey];
 __weak typeof(self) weak=self;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,20*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  LabCore *owner=weak;
  if(owner.offeredUnlock==context){[context invalidate];owner.offeredUnlock=nil;owner.unlockAccount=nil;}
 });
}
- (void)allowTokenRotation:(LAContext *)context {
 self.writeContext=context;self.writeClearAllowed=YES;self.writes=2;self.writeIssued=LabElapsedNow();
 __weak typeof(self) weak=self;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  LabCore *owner=weak;if(owner.writeContext==context)[owner clearWriteGrant];
 });
}
- (BOOL)finishAuthentication:(LAContext *)context generation:(NSUInteger)generation account:(NSString *)account {
 if(generation!=self.authorizationGeneration||context!=self.authenticationContext)return NO;
 self.biometricBusy=NO;self.authenticationContext=nil;
 return [self hasLogin]&&[account isEqual:[self biometryKey]];
}
- (void)readIDToken:(LAContext *)context account:(NSString *)account generation:(NSUInteger)generation silent:(BOOL)silent reply:(LabReply)reply {
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
  OSStatus status;NSData *data=KeyRead(account,context,&status);
  Main(^{
   if(![self finishAuthentication:context generation:generation account:account]){reply(nil,@"biometry_denied");return;}
   if(silent&&(status==errSecInteractionNotAllowed||status==errSecAuthFailed||status==errSecInteractionRequired)){
    [context invalidate];[self log:@"native.unlock_keychain" fields:@{@"status":@"prompt_required"}];
    if(self.probesSuspended){reply(nil,@"biometry_denied");return;}
    [self biometry:@"WebAppBiometryRequestAuth" args:@{} reply:reply];return;
   }
   NSString *value=status==errSecSuccess?[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]:nil;
   if(!value.length||value.length>8192){
    [self log:@"native.unlock_keychain" fields:@{@"status":status==errSecItemNotFound?@"missing":@"denied"}];
    [context invalidate];reply(nil,status==errSecItemNotFound?@"biometry_token_not_found":@"biometry_denied");return;}
   if(silent)[self log:@"native.unlock_keychain" fields:@{@"status":@"reused"}];
   [self allowTokenRotation:context];reply(@{@"token":value},nil);
  });
 });
}
// A successful Face ID callback can precede applicationDidBecomeActive.
// In that interval a reply would let the page clear its key, then have the
// next call (saving its replacement) rejected by the foreground-only bridge.
- (void)completePrompt:(LAContext *)context generation:(NSUInteger)generation account:(NSString *)account
                success:(BOOL)success completion:(void (^)(BOOL))completion {
 NSTimeInterval completed=LabElapsedNow();
 LabPromptDecision (^decision)(BOOL)=^LabPromptDecision(BOOL active){
  BOOL current=generation==self.authorizationGeneration&&self.authenticationContext==context;
  return LabPromptResult(success,current,account,[self loginBinding],active,completed,LabElapsedNow());
 };
 LabPromptDecision result=decision(!self.probesSuspended);
 if(result!=LabPromptWait){completion(result==LabPromptContinue);return;}
 [self log:@"native.biometry_wait" fields:@{@"status":@"inactive"}];
 self.pendingPrompt=^(BOOL active){completion(active&&decision(active)==LabPromptContinue);};
 __weak typeof(self) weak=self;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  LabCore *owner=weak;
  if(owner.authenticationContext==context&&owner.pendingPrompt)[owner resolvePrompt:NO];
 });
}
- (void)biometry:(NSString *)event args:(NSDictionary *)args reply:(LabReply)reply {
 if(![self hasLogin]){reply(nil,@"login_required");return;}
 if([event isEqual:@"WebAppBiometryGetInfo"]){reply([self biometryInfo],nil);return;}
 if(self.biometricBusy){reply(nil,@"operation_busy");return;}
 BOOL write=[event isEqual:@"WebAppBiometryUpdateToken"],read=[event isEqual:@"WebAppBiometryRequestAuth"];
 if(!read&&!write&&![event isEqual:@"WebAppBiometryRequestAccess"]){reply(nil,@"biometry_denied");return;}
 NSString *token=args[@"token"]==NSNull.null?@"":args[@"token"];
 if(write&&(![token isKindOfClass:NSString.class]||token.length>8192)){reply(nil,@"invalid_biometry_token");return;}
 if(write&&self.writes>0&&!LabLockRequired(self.writeIssued,LabElapsedNow(),30)){[self writeBiometry:token reply:reply];return;}
 [self clearWriteGrant];
 NSUInteger generation=self.authorizationGeneration;NSString *account=[self biometryKey];
 LAContext *offered=self.offeredUnlock;
 BOOL reuse=read&&offered&&LabUnlockReadAllowed(self.unlockAccount,account,self.unlockIssued,LabElapsedNow());
 self.offeredUnlock=nil;self.unlockAccount=nil;
 if(reuse){
  self.authenticationContext=offered;self.biometricBusy=YES;
  [self readIDToken:offered account:account generation:generation silent:YES reply:reply];return;
 }
 [offered invalidate];
 LAContext *ctx=LAContext.new;ctx.localizedFallbackTitle=@"";
 if(![ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:nil]){reply(nil,@"biometry_unavailable");return;}
 self.authenticationContext=ctx;self.biometricBusy=YES;
 [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics localizedReason:@"Доступ к вашему Цифровому ID" reply:^(BOOL success,NSError *error){
  Main(^{
   [self completePrompt:ctx generation:generation account:account success:success completion:^(BOOL approved){
    if(approved&&read){[self readIDToken:ctx account:account generation:generation silent:NO reply:reply];return;}
    if(![self finishAuthentication:ctx generation:generation account:account]||!approved){
     [ctx invalidate];reply(nil,@"biometry_denied");return;
    }
    NSMutableDictionary *next=[self.record mutableCopy];next[@"bioAllowed"]=@YES;
    if(!Save(next)){[ctx invalidate];reply(nil,@"storage_failed");return;}
    self.record=next;[self allowTokenRotation:ctx];
    if(write)[self writeBiometry:token reply:reply];else reply([self biometryInfo],nil);
   }];
  });
 }];
}
- (void)writeBiometry:(NSString *)token reply:(LabReply)reply {
 if(!self.writeContext||self.writes<=0||LabLockRequired(self.writeIssued,LabElapsedNow(),30)){
  [self clearWriteGrant];reply(nil,@"biometry_denied");return;
 }
 BOOL ok;
 if(token.length){
  ok=KeyWrite([self biometryKey],[token dataUsingEncoding:NSUTF8StringEncoding],YES,self.writeContext);
  [self clearWriteGrant];
 }else{
  if(!self.writeClearAllowed){reply(nil,@"biometry_denied");return;}
  self.writeClearAllowed=NO;ok=KeyDelete([self biometryKey]);self.writes--;
 }
 if(!ok){
  [self log:@"native.biometry_write" fields:@{@"status":@"keychain_failed"}];
  [self clearWriteGrant];reply(nil,@"storage_failed");return;
 }
 NSMutableDictionary *next=[self.record mutableCopy];
 next[@"bioToken"]=@(token.length>0);
 if(!Save(next)){
  [self log:@"native.biometry_write" fields:@{@"status":@"record_failed"}];
  [self clearWriteGrant];reply(nil,@"storage_failed");return;
 }
 self.record=next;
 [self log:@"native.biometry_write" fields:@{@"status":token.length?@"updated":@"removed"}];
 reply(@{@"status":token.length?@"updated":@"removed"},nil);
}
- (BOOL)cancelExternal{if(self.storeBlocked||self.callbackBusy)return NO;NSMutableDictionary *next=[self.record mutableCopy];[next removeObjectsForKeys:@[@"photoExpires",@"esiaState",@"esiaExpires"]];if(!Save(next))return NO;self.record=next;self.photoUntil=nil;self.pendingState=nil;self.pendingStateUntil=nil;self.externalRevision++;[self log:@"native.external_cancelled" fields:@{}];return YES;}
- (BOOL)beginPhoto{if(self.callbackBusy||![self hasLogin])return NO;NSDate *expires=[NSDate dateWithTimeIntervalSinceNow:1200];NSMutableDictionary *next=[self.record mutableCopy];next[@"photoExpires"]=@(expires.timeIntervalSince1970);if(!Save(next))return NO;self.record=next;self.photoUntil=expires;[self log:@"native.photo_started" fields:@{}];return YES;}
- (NSDictionary *)savedPreferences{return [self.record[@"preferences"]isKindOfClass:NSDictionary.class]?self.record[@"preferences"]:@{};}
- (NSDictionary *)preferences{
 NSMutableDictionary *result=[self.savedPreferences mutableCopy];
 result[@"display"]=LabPreferredDisplay(self.record);
 return result;
}
- (BOOL)savePreferences:(NSDictionary *)values{if(self.storeBlocked)return NO;NSMutableDictionary *next=[self.record mutableCopy];NSMutableDictionary *prefs=[self.savedPreferences mutableCopy];[prefs addEntriesFromDictionary:values];next[@"preferences"]=prefs;if(!Save(next))return NO;self.record=next;return YES;}
- (BOOL)saveAutoReplyState:(NSDictionary *)state{if(self.storeBlocked||![self hasLogin])return NO;NSMutableDictionary *next=[self.record mutableCopy];next[@"autoReply"]=state;if(!Save(next))return NO;self.record=next;return YES;}
- (BOOL)logout{if(self.storeBlocked||self.callbackBusy||self.biometricBusy)return NO;NSMutableDictionary *next=[self.record mutableCopy];[next removeObjectsForKeys:@[@"token",@"loginBinding",@"photoExpires",@"esiaState",@"esiaExpires",@"autoReply"]];next[@"storage"]=[NSMutableDictionary dictionary];next[@"bioAllowed"]=@NO;next[@"bioToken"]=@NO;if(!Save(next))return NO;self.externalRevision++;[self setTransportActive:NO];[self close];[self setTransportActive:YES];self.signedData=nil;self.lastLaunch=nil;self.photoUntil=nil;self.pendingState=nil;self.pendingStateUntil=nil;if(!KeyDelete([self biometryKey]))[self log:@"native.keychain_cleanup_failed" fields:@{}];self.record=next;return YES;}
@end
