#import "LabPhotoReturn.h"

#define CHECK(...) do{count++;if(!(__VA_ARGS__)){fprintf(stderr,"photo return test failed at %d\n",__LINE__);return 1;}}while(0)

static NSDictionary *Response(NSInteger code, id json) {
    NSData *encoded=[NSJSONSerialization dataWithJSONObject:json options:0 error:NULL];
    return @{@"status":@(code),@"body":[[NSString alloc]initWithData:encoded encoding:NSUTF8StringEncoding]};
}

int main(void) {
 @autoreleasepool {
    int count=0;
    NSDate *now=[NSDate dateWithTimeIntervalSince1970:100];
    NSDate *until=[now dateByAddingTimeInterval:1200];
    NSDate *other=[now dateByAddingTimeInterval:1201];
    NSDate *past=[now dateByAddingTimeInterval:-1];
    // Activation before unlock must neither send the URL nor issue a probe.
    CHECK(LabPlanReturn(NO,NO,YES,YES,NO,until,nil,now)==LabReturnWait);
    CHECK(LabPlanReturn(NO,NO,NO,YES,NO,until,nil,now)==LabReturnNone);
    CHECK(LabPlanReturn(YES,NO,YES,YES,NO,until,nil,now)==LabReturnCallback);
    CHECK(LabPlanReturn(YES,NO,YES,NO,NO,until,until,now)==LabReturnCallback);
    CHECK(LabPlanReturn(YES,NO,YES,NO,YES,nil,nil,now)==LabReturnCallback);
    CHECK(LabPlanReturn(YES,YES,YES,YES,NO,until,nil,now)==LabReturnWait);
    CHECK(LabPlanReturn(YES,YES,NO,YES,NO,until,nil,now)==LabReturnWait);
    // Cold start, background resume and a second photo request after a prior check.
    CHECK(LabPlanReturn(YES,NO,NO,YES,NO,until,nil,now)==LabReturnInspect);
    CHECK(LabPlanReturn(YES,NO,NO,YES,NO,until,other,now)==LabReturnInspect);
    CHECK(LabPlanReturn(YES,NO,NO,YES,NO,until,until,now)==LabReturnNone);
    CHECK(LabPlanReturn(YES,NO,NO,NO,NO,until,nil,now)==LabReturnNone);
    CHECK(LabPlanReturn(YES,NO,NO,YES,YES,until,nil,now)==LabReturnNone);
    CHECK(LabPlanReturn(YES,NO,NO,YES,NO,nil,nil,now)==LabReturnNone);
    CHECK(LabPlanReturn(YES,NO,NO,YES,NO,now,nil,now)==LabReturnNone);
    CHECK(LabPlanReturn(YES,NO,NO,YES,NO,past,nil,now)==LabReturnNone);

    // A deferred URL cannot cross intents, cancellation, expiry or a new operation.
    CHECK(LabReturnMatches(YES,until,YES,until,now));
    CHECK(LabReturnMatches(NO,until,NO,until,now));
    CHECK(!LabReturnMatches(YES,until,NO,until,now));
    CHECK(!LabReturnMatches(NO,until,YES,until,now));
    CHECK(!LabReturnMatches(NO,until,NO,other,now));
    CHECK(!LabReturnMatches(NO,until,NO,nil,now));
    CHECK(!LabReturnMatches(NO,nil,NO,until,now));
    CHECK(!LabReturnMatches(NO,until,NO,until,until));
    CHECK(!LabReturnMatches(NO,past,NO,past,now));

    NSDictionary *created=@{@"status":@"photo_created",@"photo":@"SYNTHETIC_PHOTO"};
    CHECK([LabPhotoStatus(Response(200,created)) isEqual:@"photo_created"]);
    CHECK([LabPhotoStatus(Response(200,@{@"status":@"valid"})) isEqual:@"valid"]);
    CHECK([LabPhotoStatus(Response(200,@{@"status":@"photo_created"})) isEqual:@"photo_missing"]);
    for(id missing in @[NSNull.null,@"",@42,@[],@{}])
        CHECK([LabPhotoStatus(Response(200,@{@"status":@"photo_created",@"photo":missing})) isEqual:@"photo_missing"]);
    for(id invalid in @[NSNull.null,@0,@{},@[],@"raw",@{@"body":@"bad",@"status":@200},
                         @{@"body":NSNull.null,@"status":@200},Response(200,@[]),
                         Response(200,@{@"status":@"PRIVATE_STRING"}),Response(200,@{@"status":@[@"valid"]}),
                         Response(200,@{@"status":@"success",@"data":created}),Response(200,@{@"status":NSNull.null}),
                         Response(200,@{@"status":@"failed",@"photo":@"not-an-image"}),
                         Response(201,created),Response(302,created),Response(401,created),Response(500,created)]){
        CHECK([@[@"unknown",@"failed"] containsObject:LabPhotoStatus(invalid)]);
        CHECK(!LabPhotoCanContinue(LabPhotoStatus(invalid),YES));
    }
    for(NSString *status in @[@"lite_valid",@"failed",@"device_mismatch",@"invalid",@"not_found"]){
        CHECK([LabPhotoStatus(Response(200,@{@"status":status})) isEqual:status]);
        CHECK(!LabPhotoCanContinue(status,NO));
        CHECK(!LabPhotoCanContinue(status,YES));
        CHECK(!LabPhotoCanFinish(status,YES,until,until,NO,now));
    }
    CHECK(!LabPhotoCanContinue(@"photo_missing",YES));
    CHECK(!LabPhotoCanContinue(@"valid",NO));
    CHECK(LabPhotoCanContinue(@"valid",YES));
    CHECK(LabPhotoCanContinue(@"photo_created",NO));
    for(NSString *status in @[@"photo_created",@"valid"]){
        CHECK(LabPhotoCanFinish(status,YES,until,until,NO,now));
        CHECK(!LabPhotoCanFinish(status,NO,until,until,NO,now));
        CHECK(!LabPhotoCanFinish(status,YES,until,until,YES,now));
        CHECK(!LabPhotoCanFinish(status,YES,until,other,NO,now));
        CHECK(!LabPhotoCanFinish(status,YES,until,nil,NO,now));
        CHECK(!LabPhotoCanFinish(status,YES,until,until,NO,until));
        CHECK(!LabPhotoCanFinish(status,YES,past,past,NO,now));
    }
    printf("photo return: %d checks passed\n",count);
 }
 return 0;
}
