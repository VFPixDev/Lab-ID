#import "LabCore.h"
#ifdef __APPLE__
#import <CoreFoundation/CoreFoundation.h>
#endif
#import <math.h>
#ifndef __APPLE__
#define NSJSONWritingFragmentsAllowed 0
#endif
NSString *LabJSON(id value){NSData *d=[NSJSONSerialization dataWithJSONObject:value?:@{} options:NSJSONWritingFragmentsAllowed error:NULL];return d?[[NSString alloc]initWithData:d encoding:NSUTF8StringEncoding]:@"null";}
static BOOL IsBool(id v){
#ifdef __APPLE__
 return CFGetTypeID((__bridge CFTypeRef)v)==CFBooleanGetTypeID();
#else
 return [NSStringFromClass([v class])rangeOfString:@"Bool"].location!=NSNotFound;
#endif
}
static void Put(NSMutableData *d,uint64_t n,int bytes){for(int i=bytes-1;i>=0;i--){uint8_t b=(n>>(i*8))&255;[d appendBytes:&b length:1];}}
static void PackSize(NSMutableData *d,NSUInteger n,int fixed,int fixedMax,int tag8,int tag16,int tag32){if(fixedMax&&n<(NSUInteger)fixedMax)Put(d,fixed|n,1);else if(tag8&&n<256){Put(d,tag8,1);Put(d,n,1);}else if(n<65536){Put(d,tag16,1);Put(d,n,2);}else{Put(d,tag32,1);Put(d,n,4);}}
static void Pack(NSMutableData *d,id v,int depth){
 if(depth>32)[NSException raise:@"protocol" format:@"depth"];
 if(!v||v==NSNull.null){Put(d,0xc0,1);return;}
 if([v isKindOfClass:NSString.class]){NSData *b=[v dataUsingEncoding:NSUTF8StringEncoding];PackSize(d,b.length,0xa0,32,0xd9,0xda,0xdb);[d appendData:b];return;}
 if([v isKindOfClass:NSData.class]){PackSize(d,[v length],0,0,0xc4,0xc5,0xc6);[d appendData:v];return;}
 if([v isKindOfClass:NSNumber.class]){if(IsBool(v)){Put(d,[v boolValue]?0xc3:0xc2,1);return;}const char *t=[v objCType];if(t[0]=='f'||t[0]=='d'){double f=[v doubleValue];if(!isfinite(f))[NSException raise:@"protocol" format:@"number"];uint64_t b;memcpy(&b,&f,8);Put(d,0xcb,1);Put(d,b,8);return;}int64_t n=[v longLongValue];if(n>=0&&n<128)Put(d,n,1);else if(n>=-32&&n<0)Put(d,(uint8_t)n,1);else{Put(d,n<0?0xd3:0xcf,1);Put(d,(uint64_t)n,8);}return;}
 if([v isKindOfClass:NSArray.class]){PackSize(d,[v count],0x90,16,0,0xdc,0xdd);for(id item in v)Pack(d,item,depth+1);return;}
 if([v isKindOfClass:NSDictionary.class]){PackSize(d,[v count],0x80,16,0,0xde,0xdf);for(id key in v){if(![key isKindOfClass:NSString.class])[NSException raise:@"protocol" format:@"key"];Pack(d,key,depth+1);Pack(d,[v objectForKey:key],depth+1);}return;}
 [NSException raise:@"protocol" format:@"type"];
}
typedef struct {const uint8_t *p;NSUInteger n,i;} Reader;
static uint64_t Get(Reader *r,int n){if(n<0||r->i+(NSUInteger)n>r->n)[NSException raise:@"protocol" format:@"truncated"];uint64_t v=0;for(int k=0;k<n;k++)v=(v<<8)|r->p[r->i++];return v;}
static id Unpack(Reader *r,int depth);
static id Blob(Reader *r,NSUInteger n,BOOL string){if(n>8*1024*1024||r->i+n>r->n)[NSException raise:@"protocol" format:@"bounds"];NSData *d=[NSData dataWithBytes:r->p+r->i length:n];r->i+=n;if(!string)return d;NSString *s=[[NSString alloc]initWithData:d encoding:NSUTF8StringEncoding];if(!s)[NSException raise:@"protocol" format:@"utf8"];return s;}
static id List(Reader *r,NSUInteger n,BOOL map,int depth){if(n>100000)[NSException raise:@"protocol" format:@"count"];if(map){NSMutableDictionary *d=[NSMutableDictionary dictionary];for(NSUInteger i=0;i<n;i++){id k=Unpack(r,depth+1);if([k isKindOfClass:NSNumber.class])k=[k stringValue];if(![k isKindOfClass:NSString.class])[NSException raise:@"protocol" format:@"map_key_type"];if([d objectForKey:k])[NSException raise:@"protocol" format:@"duplicate_key"];[d setObject:Unpack(r,depth+1) forKey:k];}return d;}NSMutableArray *a=[NSMutableArray array];for(NSUInteger i=0;i<n;i++)[a addObject:Unpack(r,depth+1)];return a;}
static id Unpack(Reader *r,int depth){
 if(depth>32)[NSException raise:@"protocol" format:@"depth"];int t=(int)Get(r,1);if(t<128)return @(t);if(t>=224)return @((int8_t)t);if((t&0xe0)==0xa0)return Blob(r,t&31,YES);if((t&0xf0)==0x90)return List(r,t&15,NO,depth);if((t&0xf0)==0x80)return List(r,t&15,YES,depth);
 switch(t){case 0xc0:return NSNull.null;case 0xc2:return @(NO);case 0xc3:return @(YES);case 0xcc:return @(Get(r,1));case 0xcd:return @(Get(r,2));case 0xce:return @(Get(r,4));case 0xcf:return @(Get(r,8));case 0xd0:return @((int8_t)Get(r,1));case 0xd1:return @((int16_t)Get(r,2));case 0xd2:return @((int32_t)Get(r,4));case 0xd3:return @((int64_t)Get(r,8));case 0xca:{uint32_t b=(uint32_t)Get(r,4);float f;memcpy(&f,&b,4);if(!isfinite(f))[NSException raise:@"protocol" format:@"float"];return @(f);}case 0xcb:{uint64_t b=Get(r,8);double f;memcpy(&f,&b,8);if(!isfinite(f))[NSException raise:@"protocol" format:@"float"];return @(f);}case 0xd9:return Blob(r,Get(r,1),YES);case 0xda:return Blob(r,Get(r,2),YES);case 0xdb:return Blob(r,Get(r,4),YES);case 0xc4:return Blob(r,Get(r,1),NO);case 0xc5:return Blob(r,Get(r,2),NO);case 0xc6:return Blob(r,Get(r,4),NO);case 0xdc:return List(r,Get(r,2),NO,depth);case 0xdd:return List(r,Get(r,4),NO,depth);case 0xde:return List(r,Get(r,2),YES,depth);case 0xdf:return List(r,Get(r,4),YES,depth);default:break;}
 NSUInteger n=0;if(t>=0xd4&&t<=0xd8)n=1<<(t-0xd4);else if(t>=0xc7&&t<=0xc9)n=Get(r,1<<(t-0xc7));else[NSException raise:@"protocol" format:@"tag"];
 int ext=(int8_t)Get(r,1);NSData *d=Blob(r,n,NO);if(ext!=1)return @{@"type":@(ext),@"data":d};Reader inner={d.bytes,d.length,0};id result=Unpack(&inner,depth+1);if(inner.i!=inner.n)[NSException raise:@"protocol" format:@"extension bounds"];return result;
}
NSData *LabFrame(int command,int sequence,int opcode,id payload){@try{NSMutableData *d=[NSMutableData data];if(payload)Pack(d,payload,0);if(d.length>8*1024*1024)return nil;NSMutableData *out=[NSMutableData data];Put(out,10,1);Put(out,command,1);Put(out,sequence,2);Put(out,opcode,2);Put(out,0,1);Put(out,d.length,3);[out appendData:d];return out;}@catch(NSException *e){return nil;}}
NSDictionary *LabParseDetailed(NSData *data,NSDictionary **diagnostic){NSMutableDictionary *info=[@{@"wireBytes":@(data.length),@"stage":@"header",@"reason":@"invalid_header"}mutableCopy];if(diagnostic)*diagnostic=info;@try{
 Reader r={data.bytes,data.length,0};if(Get(&r,1)!=10)return nil;int cmd=(int)Get(&r,1),seq=(int16_t)Get(&r,2),op=(int16_t)Get(&r,2),compression=(int)Get(&r,1);NSUInteger len=Get(&r,3);if(len+10!=data.length||len>8*1024*1024)return nil;NSData *body=[data subdataWithRange:NSMakeRange(10,len)];
 [info addEntriesFromDictionary:@{@"cmd":@(cmd),@"seq":@(seq),@"opcode":@(op),@"compressed":@(compression!=0),@"stage":@"lz4",@"reason":@"invalid_lz4"}];
 if(compression){const uint8_t *p=body.bytes;NSMutableData *out=[NSMutableData dataWithLength:8*1024*1024];uint8_t *dst=out.mutableBytes;NSUInteger i=0,w=0;while(i<len){int t=p[i++];NSUInteger literal=t>>4;if(literal==15){int b;do{if(i>=len)return nil;b=p[i++];literal+=b;}while(b==255);}if(i+literal>len||w+literal>out.length)return nil;memcpy(dst+w,p+i,literal);i+=literal;w+=literal;if(i==len)break;if(i+2>len)return nil;NSUInteger offset=p[i]|(p[i+1]<<8);i+=2;if(!offset||offset>w)return nil;NSUInteger count=(t&15)+4;if((t&15)==15){int b;do{if(i>=len)return nil;b=p[i++];count+=b;}while(b==255);}if(w+count>out.length)return nil;for(NSUInteger k=0;k<count;k++){dst[w]=dst[w-offset];w++;}}[out setLength:w];body=out;}
 [info addEntriesFromDictionary:@{@"stage":@"msgpack",@"reason":@"trailing_bytes",@"bodyBytes":@(body.length)}];Reader b={body.bytes,body.length,0};id value=len?Unpack(&b,0):NSNull.null;if(b.i!=b.n)return nil;if(diagnostic)*diagnostic=nil;return @{ @"cmd":@(cmd),@"seq":@(seq),@"opcode":@(op),@"payload":value};
 }@catch(NSException *e){NSSet *known=[NSSet setWithArray:@[@"truncated",@"bounds",@"utf8",@"depth",@"count",@"map_key_type",@"duplicate_key",@"float",@"tag",@"extension",@"extension bounds"]];[info setObject:[known containsObject:e.reason]?e.reason:@"invalid_msgpack" forKey:@"reason"];return nil;}}
NSDictionary *LabParse(NSData *data){return LabParseDetailed(data,NULL);}
NSDictionary *LabQRParameters(id value){if(![value isKindOfClass:NSDictionary.class])return nil;id link=[value objectForKey:@"qrLink"],track=[value objectForKey:@"trackId"],ttl=[value objectForKey:@"ttl"];if(![link isKindOfClass:NSString.class]||[link length]>8192||![track isKindOfClass:NSString.class]||![track length]||[track length]>8192||![ttl isKindOfClass:NSNumber.class]||IsBool(ttl)||!isfinite([ttl doubleValue])||[ttl doubleValue]<=0)return nil;NSURLComponents *u=[NSURLComponents componentsWithString:link];if(![u.scheme isEqual:@"https"]||![u.host isEqual:@"max.ru"]||!([u.path isEqual:@"/:auth"]||[u.path hasPrefix:@"/:auth/"])||u.user||u.password||u.port||u.fragment)return nil;id interval=[value objectForKey:@"pollingInterval"]?:[value objectForKey:@"pollInterval"];double ms=[interval isKindOfClass:NSNumber.class]?[interval doubleValue]:3000;if(!isfinite(ms)||ms<=0)ms=3000;return @{@"link":u.URL,@"trackId":track,@"ttl":@(MIN(600,[ttl doubleValue]/1000)),@"interval":@(MAX(1,MIN(10,ms/1000)))};}
// The official web client keeps polling when loginAvailable is absent/false.
// Unknown shapes stay unconfirmed until TTL; only numeric true can finish login.
NSString *LabQRConfirmationState(id value){
 if(![value isKindOfClass:NSDictionary.class]||[value objectForKey:@"error"])return @"unsupported";
 id status=[value objectForKey:@"status"];if(![status isKindOfClass:NSDictionary.class])return @"unsupported";
 id available=[status objectForKey:@"loginAvailable"];if(!available)return @"waiting";
 if(![available isKindOfClass:NSNumber.class])return @"unsupported";
 if([available isEqual:@(YES)])return @"confirmed";
 return [available isEqual:@(NO)]?@"waiting":@"unsupported";
}
// Only fixed server codes and local categories may enter an exported report.
static BOOL LoginFailure(NSString *code){
 return [@[@"login.token",@"login.blocked",@"login.flood",@"user.not.found",@"service.unavailable",
           @"error.limit.violate",@"auth.token-expired",@"auth.session-revoked"] containsObject:code];
}
NSString *LabSessionMessage(NSString *error){
 if(!error)return nil;
 if([@[@"login.token",@"auth.token-expired",@"auth.session-revoked"] containsObject:error])
  return @"MAX отклонил сохранённый вход. Чтобы войти заново, откройте настройки и выберите «Выйти на этом устройстве».";
 if([error isEqual:@"login.blocked"])return @"MAX ограничил вход. Проверьте доступ к аккаунту в MAX.";
 if([error isEqual:@"user.not.found"])return @"MAX не нашёл аккаунт. Проверьте доступ в MAX.";
 if([error isEqual:@"login.flood"]||[error isEqual:@"error.limit.violate"])return @"Слишком много попыток входа. Подождите и повторите позже.";
 if([error isEqual:@"service.unavailable"])return @"Сервис MAX временно недоступен. Повторите позже.";
 if([error isEqual:@"max_login_rejected"])return @"MAX не подтвердил вход. Повторите позже. Если ошибка повторится, поделитесь отчётом из настроек.";
 if([error isEqual:@"invalid_login_reply"])return @"Не удалось прочитать ответ о входе. Поделитесь отчётом из настроек.";
 return nil;
}
NSString *LabReplyError(int command,int opcode,id payload){
 id code=[payload isKindOfClass:NSDictionary.class]?[payload objectForKey:@"error"]:nil;
 BOOL auth=opcode==6||opcode==17||opcode==18||opcode==19||opcode==115||opcode==224||
           opcode==288||opcode==289||opcode==291;
 BOOL failed=auth&&[payload isKindOfClass:NSDictionary.class]&&[[payload objectForKey:@"status"]isEqual:@"failed"];
 if(command==1&&!failed&&(!auth||!code||code==NSNull.null))return nil;
 if((!code||code==NSNull.null)&&[payload isKindOfClass:NSDictionary.class])code=[payload objectForKey:@"code"];
 if([code isKindOfClass:NSDictionary.class])code=[code objectForKey:@"code"];
 if([code isKindOfClass:NSString.class]&&(LoginFailure(code)||
    [@[@"captcha.validation-failed",@"password2fa.wrong",@"auth.code-invalid"]containsObject:code]))return code;
 return opcode==19?@"max_login_rejected":@"max_request_failed";
}

// Preserve the Keychain item name from before the first rotation. A login
// token is replaceable. The ID key must remain bound to the same local login.
NSMutableDictionary *LabSessionRecord(NSMutableDictionary *record, NSString *sent, id response, NSString *binding, BOOL fresh){
 if(![response isKindOfClass:NSDictionary.class]||LabReplyError(1,19,response))return nil;
 id previous=[record objectForKey:@"token"];
 if(fresh?previous!=nil:(![previous isEqual:sent]||!binding.length))return nil;
 id next=[response objectForKey:@"token"];
 if(!next)next=sent;
 if(![next isKindOfClass:NSString.class]||![next length]||[next length]>8192||
    [next rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location!=NSNotFound||
    [next rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return nil;
 if([previous isEqual:next])return record;
 NSMutableDictionary *updated=[NSMutableDictionary dictionaryWithDictionary:record];
 [updated setObject:next forKey:@"token"];
 if(fresh)[updated removeObjectForKey:@"loginBinding"];
 else [updated setObject:binding forKey:@"loginBinding"];
 return updated;
}
NSString *LabSafeError(NSString *error){if(!error)return @"unclassified_error";if(LoginFailure(error))return error;NSSet *known=[NSSet setWithArray:@[@"max_login_rejected",@"invalid_login_reply",@"captcha_cancelled",@"captcha_unavailable",@"captcha_expired",@"phone_code_expired",@"captcha.validation-failed",@"password2fa.wrong",@"auth.code-invalid",@"auth.token-expired",@"auth.session-revoked",@"max_request_failed",@"max_not_connected",@"native_auth_connection_changed",@"native_auth_cancelled",@"profile_delete_cancelled",@"max_disconnected",@"max_connection_failed",@"max_send_failed",@"max_timeout",@"invalid_frame",@"invalid_qr_response",@"qr_expired",@"invalid_phone",@"native_pair_expired",@"already_authenticated",@"storage_failed",@"invalid_callback",@"native_photo_not_started",@"callback_state_mismatch",@"operation_busy",@"network_failed",@"unknown_auth_response",@"biometry_token_not_found",@"biometry_denied",@"biometry_unavailable",@"gosuslugi_unavailable",@"external_link_denied",@"ERROR_PHONE_MISMATCH",@"ERROR_PHONE_NO_GRANTS",@"ERROR_DIFFERENT_PHOTO_ALREADY_EXISTS",@"ERROR_ACCESS_DENIED",@"ERROR_ACCOUNT_NOT_TRUSTED",@"ERROR_STATE_NOT_FOUND",@"ERROR_ACCOUNT_ALREADY_TAKEN",@"ERROR_OID_MISMATCH",@"ERROR_UID_MISMATCH",@"ERROR_DIFFERENT_ACCOUNT_ALREADY_BOUND",@"ERROR_UNKNOWN"]];return [known containsObject:error]?error:@"unclassified_error";}
// A confirmed-photo return may carry a large signed payload. Keep a hard total
// budget and query-count bound before Foundation creates decoded query items.
static const NSUInteger PhotoReturnLimit=4*1024*1024;
static BOOL ReturnBudget(NSURL *url,NSUInteger limit){NSString *raw=url.absoluteString;if(!raw.length||raw.length>limit)return NO;NSUInteger fields=0;for(NSUInteger i=0;i<raw.length;i++)if([raw characterAtIndex:i]=='&'&&++fields>64)return NO;return YES;}
static BOOL Base(NSURLComponents *u){return u&&!u.user&&!u.password&&!u.port&&!u.fragment&&[@[@"max",@"https"]containsObject:u.scheme.lowercaseString]&&[@[@"max.ru",@"www.max.ru"]containsObject:u.host.lowercaseString]&&ReturnBudget(u.URL,PhotoReturnLimit);}
static NSDictionary *CallbackLaunch(id v,int depth){if(depth>4||![v isKindOfClass:NSDictionary.class])return nil;id bot=[v objectForKey:@"botId"]?:[v objectForKey:@"bot_id"];BOOL expected=([bot isKindOfClass:NSNumber.class]&&[bot doubleValue]==8250447)||([bot isKindOfClass:NSString.class]&&[bot isEqualToString:@"8250447"]);if(expected){id param=[v objectForKey:@"startParam"]?:[v objectForKey:@"start_param"];if(!param)return @{};return [param isKindOfClass:NSString.class]&&[param length]<=PhotoReturnLimit?@{@"startParam":param}:nil;}for(NSString *key in @[@"data",@"result",@"response"]){NSDictionary *found=CallbackLaunch([v objectForKey:key],depth+1);if(found)return found;}return nil;}
NSDictionary *LabCallbackLaunch(id value){return CallbackLaunch(value,0);}
BOOL LabAllowedAPI(NSString *raw){
 if(![raw isKindOfClass:NSString.class]||!raw.length||raw.length>20000)return NO;
 NSString *address=[raw componentsSeparatedByString:@"?"].firstObject;
 if([address rangeOfString:@"%(?:0[0-9a-f]|1[0-9a-f]|7f|5c|2e|25)" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location!=NSNotFound)return NO;
 NSURLComponents *u=[NSURLComponents componentsWithString:raw];
 if(![u.scheme isEqual:@"https"]||u.user||u.password||u.port||u.fragment)return NO;
 NSString *path=u.path,*host=u.host.lowercaseString;
 if(!path.length)return NO;
 for(NSString *part in [path componentsSeparatedByString:@"/"])if([part isEqual:@"."]||[part isEqual:@".."]||[part containsString:@"\\"]||[part rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return NO;
 if([@[@"ep.oneme.ru",@"ext-service.oneme.ru",@"digital-id.max.ru"]containsObject:host])return [path hasPrefix:@"/api/esia/v2/"];
 if(![@[@"ext-api.max.ru",@"ext-api2.max.ru"]containsObject:host])return NO;
 return [path isEqual:@"/digital-id-verify-photo"]||[path hasPrefix:@"/api/esia/v2/"]||[path rangeOfString:@"^/v[234](\\.[0-9]+)?/digital-id/" options:NSRegularExpressionSearch].location==0;
}
BOOL LabProfileDeleteNeedsConfirmation(NSString *url,NSString *method){
 return [method isKindOfClass:NSString.class]&&[method.uppercaseString isEqual:@"DELETE"]&&LabAllowedAPI(url)&&[[NSURL URLWithString:url].lastPathComponent isEqual:@"delete-profile"];
}
NSDictionary *LabAppLink(NSURL *url){if(!ReturnBudget(url,PhotoReturnLimit))return nil;NSURLComponents *u=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];if(!Base(u)||[u.path rangeOfString:@"^/[A-Za-z0-9_]{1,64}/?$" options:NSRegularExpressionSearch].location!=0)return nil;NSString *start=nil;NSMutableSet *seen=[NSMutableSet set];for(NSURLQueryItem *q in u.queryItems){if(q.name.length>80||[seen containsObject:q.name]||[q.name isEqual:@"externalCallback"])return nil;[seen addObject:q.name];if([@[@"startapp",@"startApp"]containsObject:q.name]){if(start)return nil;start=q.value;}}if(!start.length||start.length>PhotoReturnLimit)return nil;NSString *name=[u.path stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];return @{@"link":[@"https://max.ru/"stringByAppendingString:name],@"startParam":[start componentsSeparatedByString:@"&"].firstObject};}
BOOL LabCallback(NSURL *url,BOOL strict){if(!ReturnBudget(url,strict?20000:PhotoReturnLimit))return NO;NSURLComponents *u=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];if(!Base(u))return NO;NSMutableDictionary *q=[NSMutableDictionary dictionary];for(NSURLQueryItem *x in u.queryItems){if([q objectForKey:x.name]||!x.value||x.name.length>80||x.value.length>(strict?16000:PhotoReturnLimit))return NO;[q setObject:x.value forKey:x.name];}if(![[q objectForKey:@"externalCallback"]isEqualToString:@"1"])return NO;if(!strict)return u.path.length<256;return [@[@"/",@"/:current",@""]containsObject:u.path]&&[[q objectForKey:@"type"]isEqualToString:@"4"]&&[[q objectForKey:@"code"]length]>0&&[[q objectForKey:@"state"]length]>0&&[[q objectForKey:@"state"]length]<=2048;}
NSDictionary *LabLinkShape(NSURL *url){NSUInteger length=url.absoluteString.length;if(!url||!ReturnBudget(url,PhotoReturnLimit))return @{@"status":url?@"over_budget":@"missing",@"urlLength":@(length),@"overLegacyLimit":@(length>20000)};NSURLComponents *u=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];NSMutableArray *keys=[NSMutableArray array];NSSet *known=[NSSet setWithArray:@[@"type",@"code",@"state",@"externalCallback",@"url",@"link",@"photo",@"photo_hash",@"hash",@"startapp",@"startApp",@"startParam"]];for(NSURLQueryItem *q in u.queryItems){[keys addObject:@{@"key":[known containsObject:q.name]?q.name:@"other",@"length":@(q.value.length)}];}NSSet *hosts=[NSSet setWithArray:@[@"max.ru",@"www.max.ru",@"labid",@"pair",@"photo",@"external"]];NSSet *paths=[NSSet setWithArray:@[@"/",@"",@"/:current",@"/trustedphoto",@"/digital-id"]];return @{@"urlLength":@(length),@"overLegacyLimit":@(length>20000),@"scheme":[@[@"max",@"labid",@"https"]containsObject:u.scheme.lowercaseString]?u.scheme.lowercaseString:@"other",@"host":[hosts containsObject:u.host.lowercaseString]?u.host.lowercaseString:@"other",@"path":[paths containsObject:u.path]?u.path:@"other",@"pathLength":@(u.path.length),@"query":keys,@"fragmentLength":@(u.fragment.length)};}
NSString *LabBusinessError(NSString *value){if(![value isKindOfClass:NSString.class]||value.length>16000)return nil;NSSet *codes=[NSSet setWithArray:@[@"ERROR_PHONE_MISMATCH",@"ERROR_PHONE_NO_GRANTS",@"ERROR_DIFFERENT_PHOTO_ALREADY_EXISTS",@"ERROR_ACCESS_DENIED",@"ERROR_ACCOUNT_NOT_TRUSTED",@"ERROR_STATE_NOT_FOUND",@"ERROR_ACCOUNT_ALREADY_TAKEN",@"ERROR_OID_MISMATCH",@"ERROR_UID_MISMATCH",@"ERROR_DIFFERENT_ACCOUNT_ALREADY_BOUND"]];if([codes containsObject:value])return value;if([value hasPrefix:@"ERROR_"])return @"ERROR_UNKNOWN";NSString *b=[[value stringByReplacingOccurrencesOfString:@"-" withString:@"+"]stringByReplacingOccurrencesOfString:@"_" withString:@"/"];while(b.length%4)b=[b stringByAppendingString:@"="];NSData *d=[[NSData alloc]initWithBase64EncodedString:b options:0];id object=d?[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]:nil;if([object isKindOfClass:NSDictionary.class]){
 id error=[object objectForKey:@"guError"];
 if([error isKindOfClass:NSString.class]&&[error length])return [codes containsObject:error]?error:@"ERROR_UNKNOWN";
 }
 return nil;
}
static BOOL HexDigit(unichar c){
 return (c>='0'&&c<='9')||(c>='a'&&c<='f')||(c>='A'&&c<='F');
}
NSDictionary *LabLaunchAuthorization(NSArray *items,NSString *start){
 // Keep the signed bytes unchanged. Inspect fields only to identify refusal.
 NSString *raw=nil,*business=LabBusinessError(start);
 for(NSURLQueryItem *item in items){
  if(![item.name isEqual:@"WebAppData"])continue;
  if(raw||!item.value.length)return nil;
  raw=item.value;
 }
 if(!raw.length||raw.length>8*1024*1024||[raw rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return nil;
 NSUInteger count=0;
 // Foundation implementations differ on malformed percent escapes; validate
 // the encoded input before decoding selected fields.
 for(NSUInteger i=0;i<raw.length;i++){
  unichar c=[raw characterAtIndex:i];
  if(c=='&'&&++count>128)return nil;
  if(c=='%'){
   if(i+2>=raw.length||!HexDigit([raw characterAtIndex:i+1])||!HexDigit([raw characterAtIndex:i+2]))return nil;
   i+=2;
  }
 }
 BOOL seen=NO;
 for(NSString *field in [raw componentsSeparatedByString:@"&"]){
  NSRange sep=[field rangeOfString:@"="];
  if(sep.location==NSNotFound)return nil;
  NSString *key=[[field substringToIndex:sep.location]stringByRemovingPercentEncoding];
  NSString *value=[[field substringFromIndex:sep.location+1]stringByRemovingPercentEncoding];
  if(!key.length||!value)return nil;
  if([key isEqual:@"start_param"]){
   if(seen)return nil;
   seen=YES;business=LabBusinessError(value)?:business;
  }
 }
 return business?@{@"data":raw,@"error":business}:@{@"data":raw};
}
