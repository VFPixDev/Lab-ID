#import "LabPolicy.h"
#import <math.h>
#include <time.h>
#ifdef __APPLE__
#import <CoreFoundation/CoreFoundation.h>
#endif
NSTimeInterval LabElapsedNow(void){
#ifdef __APPLE__
 // Darwin's monotonic clock includes sleep. Never persist its absolute value.
 return clock_gettime_nsec_np(CLOCK_MONOTONIC)/1e9;
#else
 struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec/1e9;
#endif
}
BOOL LabLockRequired(NSTimeInterval left,NSTimeInterval now,NSTimeInterval delay){
 return !isfinite(left)||!isfinite(now)||!isfinite(delay)||left<0||now<left||delay<0||delay>120||now-left>=delay;
}
BOOL LabUnlockReadAllowed(NSString *account,NSString *current,NSTimeInterval issued,NSTimeInterval now){
 return [account isKindOfClass:NSString.class]&&account.length&&[account isEqual:current]&&issued>0&&!LabLockRequired(issued,now,20);
}
static BOOL Dict(id v){return [v isKindOfClass:NSDictionary.class];}
static BOOL Number(id v){
 if(![v isKindOfClass:NSNumber.class])return NO;
#ifdef __APPLE__
 return CFGetTypeID((__bridge CFTypeRef)v)!=CFBooleanGetTypeID();
#else
 return strcmp([v objCType],@encode(BOOL))!=0;
#endif
}
LabPromptDecision LabPromptResult(BOOL success,BOOL sameRequest,NSString *account,NSString *current,BOOL active,NSTimeInterval completed,NSTimeInterval now){
 if(!success||!sameRequest||!account.length||![account isEqual:current]||
    completed<=0||LabLockRequired(completed,now,5))return LabPromptReject;
 return active?LabPromptContinue:LabPromptWait;
}
BOOL LabAuthorizationGranted(id response){
 id allowed=[LabIDResponse(response)objectForKey:@"authorization_status"];
 return [allowed isKindOfClass:NSNumber.class]&&[allowed isEqual:@(YES)];
}
NSNumber *LabNextChatMarker(id marker,NSUInteger count){
 if(count>50)return nil;
 if(!marker||marker==NSNull.null)return count<50?@0:nil;
 if(!Number(marker)||[marker longLongValue]<0||![marker isEqual:@([marker longLongValue])])return nil;
 if(!count&&[marker longLongValue]!=0)return nil;
 return marker;
}
id LabStoredValueAt(id raw,NSTimeInterval nowMilliseconds){
 if(![raw isKindOfClass:NSString.class])return nil;
 id value=[NSJSONSerialization JSONObjectWithData:[raw dataUsingEncoding:NSUTF8StringEncoding] options:NSJSONReadingAllowFragments error:NULL];
 if(!value)return raw;
 if(Dict(value)&&[value objectForKey:@"data"]&&[value objectForKey:@"timestamp"]){
  id stamp=[value objectForKey:@"timestamp"],ttl=[value objectForKey:@"ttl"];
  if(!Number(stamp)||[stamp doubleValue]<=0)return nil;
  if(ttl&&ttl!=NSNull.null){if(!Number(ttl)||[ttl doubleValue]<0)return nil;if([ttl doubleValue]>0&&(nowMilliseconds<[stamp doubleValue]||nowMilliseconds-[stamp doubleValue]>[ttl doubleValue]))return nil;}
  value=[value objectForKey:@"data"];
 }
 return value==NSNull.null?nil:value;
}
id LabStoredValue(id raw){return LabStoredValueAt(raw,NSDate.date.timeIntervalSince1970*1000);}

NSDictionary *LabIDResponse(id response){
 if(!Dict(response)||![[response objectForKey:@"status"]isEqual:@200])return nil;
 id body=[response objectForKey:@"body"];if(![body isKindOfClass:NSString.class])return nil;
 id json=[NSJSONSerialization JSONObjectWithData:[body dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
 if(!Dict(json)||![[json objectForKey:@"status"]isEqual:@"success"]||!Dict([json objectForKey:@"data"]))return nil;return [json objectForKey:@"data"];
}
NSString *LabNativeQR(id response){id code=[LabIDResponse(response)objectForKey:@"session_id"];if(![code isKindOfClass:NSString.class]||![code length]||[[code dataUsingEncoding:NSUTF8StringEncoding]length]>2048||[[code stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length]==0||[code rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return nil;return code;}
NSNumber *LabDialogPeer(id chat,NSNumber *owner){
 if(!Dict(chat)||!Number(owner)||[owner longLongValue]<=0||![[chat objectForKey:@"type"]isEqual:@"DIALOG"]||!Number([chat objectForKey:@"id"]))return nil;
 id parts=[chat objectForKey:@"participants"];if(!Dict(parts)||[parts count]!=2)return nil;
 NSString *me=[owner stringValue];if(![parts objectForKey:me])return nil;NSNumber *peer=nil;
 for(id key in parts){if(![key isKindOfClass:NSString.class]||[key length]>19||[key length]==0||[key rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet]invertedSet]].location!=NSNotFound)return nil;if(![key isEqual:me]){peer=@([key longLongValue]);if(![key isEqual:peer.stringValue])return nil;}}
 return [peer longLongValue]>0&&![peer isEqual:owner]?peer:nil;
}
BOOL LabAutoCanReply(id messages,NSNumber *owner,NSNumber *peer,NSTimeInterval since,NSTimeInterval now){
 // A full history page is ambiguous: fail closed instead of messaging an old conversation.
 if(!Number(owner)||!Number(peer)||[owner longLongValue]<=0||[peer longLongValue]<=0||[owner isEqual:peer]||!isfinite(since)||!isfinite(now)||![messages isKindOfClass:NSArray.class]||[messages count]==0||[messages count]>=100||since<=0||now<since)return NO;
 BOOL incoming=NO;
 for(id m in messages){if(!Dict(m)||!Number([m objectForKey:@"time"]))return NO;
  double time=[[m objectForKey:@"time"]doubleValue];if(!isfinite(time)||time<since||time>now+60000)return NO;
  id attaches=[m objectForKey:@"attaches"];if(attaches&&![attaches isKindOfClass:NSArray.class])return NO;BOOL service=NO;
  for(id a in attaches){if(!Dict(a))return NO;id type=[a objectForKey:@"_type"]?:[a objectForKey:@"type"];if(![type isKindOfClass:NSString.class])return NO;if([type isEqual:@"CONTROL"])service=YES;}
  if(service)continue;NSNumber *sender=[m objectForKey:@"sender"];if(!Number(sender)||![sender isEqual:peer]||[sender isEqual:owner])return NO;
  id text=[m objectForKey:@"text"];if(([text isKindOfClass:NSString.class]&&[text length]>0)||[attaches count]>0)incoming=YES;
 }
 return incoming;
}

NSNumber *LabAutoCandidate(id state,id chat,NSNumber *owner){
 if(!Dict(state)||![[state objectForKey:@"enabled"]isKindOfClass:NSNumber.class]||![[state objectForKey:@"enabled"]boolValue])return nil;
 NSNumber *peer=LabDialogPeer(chat,owner);if(!peer)return nil;
 id known=[state objectForKey:@"known"],ignored=[state objectForKey:@"ignored"],handled=[state objectForKey:@"handled"];
 if(![known isKindOfClass:NSArray.class]||(ignored&&![ignored isKindOfClass:NSArray.class])||(handled&&!Dict(handled)))return nil;
 if([known containsObject:[[chat objectForKey:@"id"]stringValue]]||[ignored containsObject:peer.stringValue]||[handled objectForKey:peer.stringValue])return nil;return peer;
}

static BOOL ValidStamp(id value){
 return ([value isKindOfClass:NSString.class]&&[value length]>0&&[value length]<=512)||
        (Number(value)&&isfinite([value doubleValue])&&[value doubleValue]>0);
}

// A preference selects a renderer, never an authorization result. An implicit
// choice must follow setup/logout and never be saved as an explicit override.
NSString *LabPreferredDisplay(NSDictionary *record){
 if(!Dict(record))return @"original";
 id preferences=[record objectForKey:@"preferences"];
 id choice=Dict(preferences)?[preferences objectForKey:@"display"]:nil;
 if([choice isEqual:@"original"]||[choice isEqual:@"native"])return choice;
 id storage=[record objectForKey:@"storage"];
 id secure=Dict(storage)?[storage objectForKey:@"secure"]:nil;
 if(!Dict(secure)||!ValidStamp(LabStoredValue([secure objectForKey:@"creation_timestamp::digitalId"])))return @"original";
 id salt=LabStoredValue([secure objectForKey:@"pin_salt::digitalId"]);
 BOOL hasPIN=[salt isKindOfClass:NSString.class]&&[salt length]>0;
 BOOL hasBiometry=[[record objectForKey:@"bioToken"]isEqual:@(YES)]&&[[record objectForKey:@"bioAllowed"]isEqual:@(YES)];
 return hasPIN||hasBiometry?@"native":@"original";
}

BOOL LabProfileBound(id security,NSString *device,id localStamp){
 if(!Dict(security)||![device isKindOfClass:NSString.class]||!device.length||![[security objectForKey:@"device_id"]isEqual:device])return NO;
 return ValidStamp(localStamp)&&[localStamp isEqual:[security objectForKey:@"timestamp"]];
}

const NSTimeInterval LabQRDisplayLimit=15;
BOOL LabQRIsFresh(NSTimeInterval issued,NSTimeInterval now){return isfinite(issued)&&isfinite(now)&&issued>0&&now>=issued&&now-issued<LabQRDisplayLimit;}

BOOL LabAutoHuman(id contact,NSNumber *peer){
 if(!Dict(contact)||!Number([contact objectForKey:@"id"])||![[contact objectForKey:@"id"]isEqual:peer])return NO;
 id options=[contact objectForKey:@"options"],status=[contact objectForKey:@"accountStatus"];
 // Optional fields use the same normal-account defaults as the public MAX client model.
 if(!options||options==NSNull.null)options=@[];
 if(![options isKindOfClass:NSArray.class])return NO;
 for(id flag in options){if(![flag isKindOfClass:NSString.class])return NO;if([@[@"BOT",@"SERVICE_ACCOUNT",@"OFFICIAL"]containsObject:flag])return NO;}
 if(status&&status!=NSNull.null&&(!Number(status)||[status integerValue]!=0))return NO;
 return YES;
}

BOOL LabWebStorageKeyAllowed(NSString *key){return [key isKindOfClass:NSString.class]&&[@[@"photo::digitalId",@"photo",@"snapshot::digitalId",@"onboarding_finished::digitalId",@"nfc_broadcast_enabled::digitalId",@"documents_data_urls::digitalId",@"documents_raw_envelope::digitalId",@"documents_normalized_fallback::digitalId",@"documents_data::digitalId",@"documents_data_url::digitalId",@"tmp_benefit_consent_hash::digitalId"]containsObject:key];}
NSString *LabDocumentStart(NSString *path){NSDictionary *aliases=@{@"/document/passport/self":@"passport",@"/document/snils/self":@"snils",@"/document/oms/self":@"oms"};NSString *alias=[aliases objectForKey:path];if(!alias)return nil;NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"docAlias":alias} options:0 error:NULL];return [data base64EncodedStringWithOptions:0];}

NSString *LabMAXAccountName(NSString *signedData){
 if(![signedData isKindOfClass:NSString.class]||![signedData length]||[signedData length]>128*1024)return nil;
 NSString *raw=nil;for(NSString *field in [signedData componentsSeparatedByString:@"&"]){NSRange equals=[field rangeOfString:@"="];NSString *key=equals.location==NSNotFound?field:[field substringToIndex:equals.location];if(![[key stringByRemovingPercentEncoding]isEqual:@"user"])continue;if(raw||equals.location==NSNotFound)return nil;raw=[field substringFromIndex:equals.location+1];}
 if(!raw.length||raw.length>16384)return nil;NSString *decoded=[[raw stringByReplacingOccurrencesOfString:@"+" withString:@" "]stringByRemovingPercentEncoding];NSData *bytes=[decoded dataUsingEncoding:NSUTF8StringEncoding];if(!bytes)return nil;
 id user=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL];if(!Dict(user))return nil;NSMutableArray *parts=[NSMutableArray array];for(NSString *key in @[@"first_name",@"last_name"]){id value=[user objectForKey:key];if(![value isKindOfClass:NSString.class]||![value length]||[value length]>128)continue;NSString *part=[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];if(!part.length||[part rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)continue;[parts addObject:part];}return parts.count?[parts componentsJoinedByString:@" "]:nil;
}

NSString *LabProfileReadiness(id security,NSString *device,id localStamp){
 if(LabProfileBound(security,device,localStamp))return @"ready";
 if(Dict(security)&&[device isKindOfClass:NSString.class]&&device.length&&[[security objectForKey:@"device_id"]isEqual:device]&&!localStamp)return @"setup_required";
 return @"binding_mismatch";
}
BOOL LabDeleteConsentAllowed(NSString *requested,NSString *current,BOOL authenticated,BOOL unlocked,BOOL visible,BOOL active,NSTimeInterval began,NSTimeInterval now){
 return [requested isKindOfClass:NSString.class]&&requested.length==36&&[requested isEqual:current]&&authenticated&&unlocked&&visible&&active&&isfinite(began)&&isfinite(now)&&began>=0&&now>=began&&now-began<60;
}
