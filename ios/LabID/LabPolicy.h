#import <Foundation/Foundation.h>
NSDictionary *LabIDResponse(id response);
NSString *LabNativeQR(id response);
NSNumber *LabDialogPeer(id chat,NSNumber *owner);
BOOL LabAutoCanReply(id messages,NSNumber *owner,NSNumber *peer,NSTimeInterval since,NSTimeInterval now);
id LabStoredValue(id raw);
NSNumber *LabAutoCandidate(id state,id chat,NSNumber *owner);
NSString *LabPreferredDisplay(NSDictionary *record);
BOOL LabProfileBound(id security,NSString *device,id localStamp);
extern const NSTimeInterval LabQRDisplayLimit;
BOOL LabQRIsFresh(NSTimeInterval issued,NSTimeInterval now);
NSTimeInterval LabElapsedNow(void);
BOOL LabLockRequired(NSTimeInterval left,NSTimeInterval now,NSTimeInterval delay);
BOOL LabUnlockReadAllowed(NSString *account,NSString *current,NSTimeInterval issued,NSTimeInterval now);
typedef NS_ENUM(NSInteger, LabPromptDecision) { LabPromptReject, LabPromptWait, LabPromptContinue };
LabPromptDecision LabPromptResult(BOOL success,BOOL sameRequest,NSString *account,NSString *current,BOOL active,NSTimeInterval completed,NSTimeInterval now);
BOOL LabAuthorizationGranted(id response);
NSNumber *LabNextChatMarker(id marker,NSUInteger count);
BOOL LabAutoHuman(id contact,NSNumber *peer);
id LabStoredValueAt(id raw,NSTimeInterval nowMilliseconds);
BOOL LabWebStorageKeyAllowed(NSString *key);
NSString *LabDocumentStart(NSString *path);

// Display-only account name, never used as document identity or authorization.
NSString *LabMAXAccountName(NSString *signedData);

NSString *LabProfileReadiness(id security,NSString *device,id localStamp);
BOOL LabDeleteConsentAllowed(NSString *requestedPage,NSString *currentPage,BOOL authenticated,BOOL unlocked,BOOL visible,BOOL active,NSTimeInterval began,NSTimeInterval now);
