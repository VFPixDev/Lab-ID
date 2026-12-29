#import "LabPhotoReturn.h"

LabReturnAction LabPlanReturn(BOOL activeAndUnlocked, BOOL running, BOOL queuedURL,
                              BOOL foregroundOrManual, BOOL documentsPending,
                              NSDate *photoUntil, NSDate *inspectedUntil, NSDate *now) {
    if (running) return LabReturnWait;
    if (queuedURL) return activeAndUnlocked ? LabReturnCallback : LabReturnWait;
    if (!activeAndUnlocked || !foregroundOrManual || documentsPending ||
        [photoUntil timeIntervalSinceDate:now] <= 0 || [photoUntil isEqual:inspectedUntil]) {
        return LabReturnNone;
    }
    return LabReturnInspect;
}

BOOL LabReturnMatches(BOOL queuedDocuments, NSDate *queuedUntil, BOOL currentDocuments,
                      NSDate *currentUntil, NSDate *now) {
    return queuedDocuments == currentDocuments && [currentUntil isEqual:queuedUntil] &&
        [currentUntil timeIntervalSinceDate:now] > 0;
}

NSString *LabPhotoStatus(id response) {
    if (![response isKindOfClass:NSDictionary.class] ||
        ![[response objectForKey:@"status"] isEqual:@200]) return @"failed";
    id body = [response objectForKey:@"body"];
    if (![body isKindOfClass:NSString.class] || ![body length] || [body length] > 8 * 1024 * 1024)
        return @"unknown";
    id result = [NSJSONSerialization JSONObjectWithData:[body dataUsingEncoding:NSUTF8StringEncoding]
                                               options:0 error:NULL];
    if (![result isKindOfClass:NSDictionary.class]) return @"unknown";
    id status = [result objectForKey:@"status"];
    if ([status isEqual:@"photo_created"]) {
        id photo = [result objectForKey:@"photo"];
        return [photo isKindOfClass:NSString.class] && [photo length] ? @"photo_created" : @"photo_missing";
    }
    for (NSString *label in @[@"valid", @"lite_valid", @"not_found", @"device_mismatch", @"invalid", @"failed"]) {
        if ([status isEqual:label]) return label;
    }
    return @"unknown";
}

BOOL LabPhotoCanContinue(NSString *status, BOOL localPhoto) {
    return [status isEqual:@"photo_created"] || ([status isEqual:@"valid"] && localPhoto);
}

BOOL LabPhotoCanFinish(NSString *status, BOOL localPhoto, NSDate *observedUntil,
                       NSDate *currentUntil, BOOL documentsPending, NSDate *now) {
    return LabReturnMatches(NO, observedUntil, documentsPending, currentUntil, now) &&
        localPhoto && LabPhotoCanContinue(status, localPhoto);
}
