#import "LabAutoReply.h"
#import "LabPolicy.h"
#import <UIKit/UIKit.h>
NSString *LabAutoDefaultText(void){return @"Я использую MAX только для Цифрового ID и могу не увидеть сообщение. Пожалуйста, свяжитесь со мной в другом мессенджере.";}
@interface LabAutoReply ()
@property(nonatomic,strong) LabCore *core;
@property(nonatomic,readwrite) BOOL busy;
@property(nonatomic,strong,readwrite) NSArray *dialogs;
@property(nonatomic) NSUInteger generation;
@end
@implementation LabAutoReply
- (instancetype)initWithCore:(LabCore *)core{if((self=[super init])){self.core=core;self.dialogs=@[];}return self;}
- (NSDictionary *)state{return [self.core.record[@"autoReply"]isKindOfClass:NSDictionary.class]?self.core.record[@"autoReply"]:@{};}
- (BOOL)current:(NSUInteger)generation token:(NSString *)token{return generation==self.generation&&[token isEqual:self.core.loginBinding]&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive;}
- (NSNumber *)owner {
 NSString *signedData=self.core.signedData;
 if(!signedData.length||signedData.length>128*1024)return nil;
 NSNumber *owner=nil;
 for(NSString *field in [signedData componentsSeparatedByString:@"&"]){
  NSRange sep=[field rangeOfString:@"="];
  if(sep.location==NSNotFound||![[[field substringToIndex:sep.location]stringByRemovingPercentEncoding]isEqual:@"user"])continue;
  if(owner)return nil;
  NSString *value=[[field substringFromIndex:sep.location+1]stringByRemovingPercentEncoding];
  if(!value.length||value.length>16384)return nil;
  id user=[NSJSONSerialization JSONObjectWithData:[value dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
  if(![user isKindOfClass:NSDictionary.class]||![user[@"id"]isKindOfClass:NSNumber.class]||[user[@"id"]longLongValue]<=0)return nil;
  owner=user[@"id"];
 }
 return owner;
}
- (void)suspend{self.generation++;self.busy=NO;self.dialogs=@[];}
- (void)finish:(NSString *)status{self.busy=NO;[self.core log:@"auto_reply.check" fields:@{@"status":status}];NSMutableDictionary *s=[[self state]mutableCopy];if(s.count){s[@"lastCheck"]=@(NSDate.date.timeIntervalSince1970);s[@"lastStatus"]=status;[self.core saveAutoReplyState:s];}if(self.changed)self.changed();}
- (void)loadDialogs:(LabReply)reply{if(self.busy){reply(nil,@"operation_busy");return;}self.busy=YES;NSUInteger generation=++self.generation;NSString *bound=self.core.loginBinding;[self.core connect:^(id v,NSString *error){if(![self current:generation token:bound]){if(generation==self.generation)self.busy=NO;reply(nil,@"operation_cancelled");return;}if(error){self.busy=NO;reply(nil,error);return;}
 [self.core loadLoginDialogs:^(id data,NSString *e){if(![self current:generation token:bound]){if(generation==self.generation)self.busy=NO;reply(nil,@"operation_cancelled");return;}if(e||![data isKindOfClass:NSDictionary.class]||![data[@"chats"]isKindOfClass:NSArray.class]){self.busy=NO;reply(nil,e?:@"invalid_chat_list");return;}NSMutableArray *all=[data[@"chats"]mutableCopy];id marker=LabNextChatMarker(data[@"chatMarker"],all.count);if(!marker){self.busy=NO;reply(nil,@"incomplete_chat_list");return;}[self page:marker all:all markers:[NSMutableSet set] generation:generation token:bound reply:reply];}];}];}
- (void)page:(id)marker all:(NSMutableArray *)all markers:(NSMutableSet *)markers generation:(NSUInteger)generation token:(NSString *)token reply:(LabReply)reply{
 if(![self current:generation token:token]){if(generation==self.generation)self.busy=NO;reply(nil,@"operation_cancelled");return;}
 if(![marker isKindOfClass:NSNumber.class]||all.count>10000||markers.count>=200){self.busy=NO;reply(nil,@"incomplete_chat_list");return;}
 if([marker longLongValue]<=0){NSMutableSet *ids=[NSMutableSet set];for(id chat in all){if(![chat isKindOfClass:NSDictionary.class]||![chat[@"id"]isKindOfClass:NSNumber.class]){self.busy=NO;reply(nil,@"invalid_chat_list");return;}NSString *key=[chat[@"id"]stringValue];if([ids containsObject:key]){self.busy=NO;reply(nil,@"incomplete_chat_list");return;}[ids addObject:key];}self.dialogs=[all copy];self.busy=NO;reply(self.dialogs,nil);return;}
 if([markers containsObject:marker]){self.busy=NO;reply(nil,@"incomplete_chat_list");return;}[markers addObject:marker];[self.core request:53 payload:@{@"marker":marker,@"count":@50} reply:^(id data,NSString *error){if(![self current:generation token:token]){if(generation==self.generation)self.busy=NO;reply(nil,@"operation_cancelled");return;}if(error||![data isKindOfClass:NSDictionary.class]||![data[@"chats"]isKindOfClass:NSArray.class]){self.busy=NO;reply(nil,error?:@"invalid_chat_list");return;}NSArray *chats=data[@"chats"];[all addObjectsFromArray:chats];id next=LabNextChatMarker(data[@"marker"],chats.count);[self page:next all:all markers:markers generation:generation token:token reply:reply];}];
}
- (void)setEnabled:(BOOL)enabled reply:(LabReply)reply{if(!enabled){[self suspend];NSMutableDictionary *s=[[self state]mutableCopy];s[@"enabled"]=@NO;if(![self.core saveAutoReplyState:s]){reply(nil,@"storage_failed");return;}if(self.changed)self.changed();reply(@YES,nil);return;}
 // Baseline completes before the opt-in is committed. Re-enabling never resets deduplication.
 [self loadDialogs:^(id value,NSString *error){if(error){reply(nil,error);return;}NSMutableDictionary *s=[[self state]mutableCopy];NSMutableSet *known=[NSMutableSet setWithArray:[s[@"known"]isKindOfClass:NSArray.class]?s[@"known"]:@[]];NSMutableDictionary *handled=[s[@"handled"]mutableCopy]?:[NSMutableDictionary dictionary];NSNumber *owner=[self owner];if(!owner){reply(nil,@"login_required");return;}for(NSDictionary *chat in value){[known addObject:[chat[@"id"]stringValue]];NSNumber *peer=LabDialogPeer(chat,owner);if(peer&&!handled[peer.stringValue])handled[peer.stringValue]=@{@"status":@"baseline",@"at":@(NSDate.date.timeIntervalSince1970),@"cid":@0};}s[@"handled"]=handled;if(known.count>20000){reply(nil,@"auto_reply_limit");return;}s[@"known"]=known.allObjects;s[@"enabled"]=@YES;s[@"enabledAt"]=@((long long)(NSDate.date.timeIntervalSince1970*1000));s[@"lastStatus"]=@"ready";if(![self.core saveAutoReplyState:s]){reply(nil,@"storage_failed");return;}if(self.changed)self.changed();reply(@YES,nil);}];
}
- (void)checkOnEntry{if(self.busy||![[self state][@"enabled"]boolValue]||![self owner])return;[self loadDialogs:^(id value,NSString *error){if(error){if(![error isEqual:@"operation_cancelled"])[self finish:@"failed"];return;}if(![[self state][@"enabled"]boolValue])return;self.busy=YES;NSUInteger generation=self.generation;NSString *bound=self.core.loginBinding;NSNumber *owner=[self owner];NSDictionary *s=[self state];NSSet *known=[NSSet setWithArray:s[@"known"]?:@[]];NSMutableArray *candidates=[NSMutableArray array];for(NSDictionary *chat in value)if(![known containsObject:[chat[@"id"]stringValue]])[candidates addObject:chat];[self process:candidates index:0 sent:0 owner:owner generation:generation token:bound];}];}
- (void)remember:(NSDictionary *)chat peer:(NSNumber *)peer outcome:(NSString *)outcome cid:(NSNumber *)cid reply:(LabReply)reply{NSMutableDictionary *s=[[self state]mutableCopy];NSMutableSet *known=[NSMutableSet setWithArray:s[@"known"]?:@[]];[known addObject:[chat[@"id"]stringValue]];if(known.count>20000){reply(nil,@"auto_reply_limit");return;}s[@"known"]=known.allObjects;if(peer){NSMutableDictionary *handled=[s[@"handled"]mutableCopy]?:[NSMutableDictionary dictionary];handled[peer.stringValue]=@{@"status":outcome,@"at":@(NSDate.date.timeIntervalSince1970),@"cid":cid?:@0};s[@"handled"]=handled;}if(![self.core saveAutoReplyState:s]){reply(nil,@"storage_failed");return;}reply(@YES,nil);}
- (void)process:(NSArray *)list index:(NSUInteger)index sent:(NSUInteger)sent owner:(NSNumber *)owner generation:(NSUInteger)generation token:(NSString *)bound{
 if(![self current:generation token:bound]||![[self state][@"enabled"]boolValue]){if(generation==self.generation)self.busy=NO;return;}if(index>=list.count||index>=100||sent>=3){[self finish:sent?@"sent":@"no_new_dialogs"];return;}
 NSDictionary *chat=list[index];NSNumber *peer=LabAutoCandidate([self state],chat,owner);BOOL excluded=!peer;
 void(^next)(NSUInteger)=^(NSUInteger total){dispatch_async(dispatch_get_main_queue(),^{[self process:list index:index+1 sent:total owner:owner generation:generation token:bound];});};
 if(excluded){[self remember:chat peer:nil outcome:@"excluded" cid:nil reply:^(id v,NSString *e){if(e)[self finish:@"storage_failed"];else next(sent);}];return;}
 [self.core request:32 payload:@{@"contactIds":@[peer]} reply:^(id data,NSString *error){if(![self current:generation token:bound]){if(generation==self.generation)self.busy=NO;return;}if(error||![data isKindOfClass:NSDictionary.class]||![data[@"contacts"]isKindOfClass:NSArray.class]){[self finish:@"failed"];return;}NSDictionary *contact=nil;for(id c in data[@"contacts"])if([c isKindOfClass:NSDictionary.class]&&[c[@"id"]isEqual:peer])contact=c;BOOL human=LabAutoHuman(contact,peer);
 if(!human){[self remember:chat peer:nil outcome:@"excluded" cid:nil reply:^(id v,NSString *e){if(e)[self finish:@"storage_failed"];else next(sent);}];return;}
 [self.core request:49 payload:@{@"chatId":chat[@"id"],@"from":@((long long)(NSDate.date.timeIntervalSince1970*1000)+86400000),@"forward":@0,@"backward":@100,@"getMessages":@YES} reply:^(id history,NSString *failure){if(![self current:generation token:bound]){if(generation==self.generation)self.busy=NO;return;}if(failure||![history isKindOfClass:NSDictionary.class]){[self finish:@"failed"];return;}BOOL eligible=LabAutoCanReply(history[@"messages"],owner,peer,[[self state][@"enabledAt"]doubleValue],NSDate.date.timeIntervalSince1970*1000);if(!eligible){NSArray *messages=[history[@"messages"]isKindOfClass:NSArray.class]?history[@"messages"]:nil;BOOL waiting=messages!=nil&&messages.count<100;for(id m in messages){BOOL control=NO;if(![m isKindOfClass:NSDictionary.class]){waiting=NO;break;}if([m[@"attaches"]isKindOfClass:NSArray.class])for(id a in m[@"attaches"])if([a isKindOfClass:NSDictionary.class]&&[(a[@"_type"]?:a[@"type"])isEqual:@"CONTROL"])control=YES;if(!control){waiting=NO;break;}}if(waiting){next(sent);return;}[self remember:chat peer:nil outcome:@"existing_or_service" cid:nil reply:^(id v,NSString *e){if(e)[self finish:@"storage_failed"];else next(sent);}];return;}
 NSDictionary *current=[self state];NSString *text=current[@"text"]?:LabAutoDefaultText();if(![text isKindOfClass:NSString.class]||!text.length||text.length>1000||[current[@"ignored"]containsObject:peer.stringValue]||! [current[@"enabled"]boolValue]){next(sent);return;}NSNumber *cid=@(-(long long)(NSDate.date.timeIntervalSince1970*1000));
 // Reserve durably BEFORE sending. Uncertain delivery is never retried automatically.
 [self remember:chat peer:peer outcome:@"delivery_unknown" cid:cid reply:^(id saved,NSString *storeError){if(storeError){[self finish:@"storage_failed"];return;}if(![self current:generation token:bound]){if(generation==self.generation)self.busy=NO;return;}[self.core request:64 payload:@{@"chatId":chat[@"id"],@"message":@{@"cid":cid,@"text":text,@"elements":@[],@"attaches":@[]},@"notify":@YES} reply:^(id ack,NSString *sendError){if(![self current:generation token:bound]){if(generation==self.generation)self.busy=NO;return;}BOOL ok=!sendError&&[ack isKindOfClass:NSDictionary.class]&&[ack[@"message"]isKindOfClass:NSDictionary.class]&&ack[@"message"][@"id"]!=nil;[self.core log:@"auto_reply.delivery" fields:@{@"status":ok?@"success":@"unknown"}];[self remember:chat peer:peer outcome:ok?@"sent":@"delivery_unknown" cid:cid reply:^(id v,NSString *e){if(e)[self finish:@"storage_failed"];else next(sent+1);}];}];}];}];}];
}
@end
