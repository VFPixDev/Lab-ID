#import <Foundation/Foundation.h>

// A delayed system URL takes precedence over a read-only foreground check.
// Neither cold launch nor Face ID alone constitutes a return from Госуслуги.
typedef NS_ENUM(NSUInteger, LabReturnAction) {
    LabReturnNone, LabReturnWait, LabReturnCallback, LabReturnInspect
};
LabReturnAction LabPlanReturn(BOOL activeAndUnlocked, BOOL running, BOOL queuedURL,
                             BOOL foregroundOrManual, BOOL documentsPending,
                             NSDate *photoUntil, NSDate *inspectedUntil, NSDate *now);

BOOL LabReturnMatches(BOOL queuedDocuments, NSDate *queuedUntil, BOOL currentDocuments,
                      NSDate *currentUntil, NSDate *now);

// Only fixed diagnostics leave the decoder. Never return the body or photo.
NSString *LabPhotoStatus(id response);
BOOL LabPhotoCanContinue(NSString *status, BOOL localPhoto);
BOOL LabPhotoCanFinish(NSString *status, BOOL localPhoto, NSDate *observedUntil,
                       NSDate *currentUntil, BOOL documentsPending, NSDate *now);
