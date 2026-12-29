#ifndef LAB_LOGIN_FLOW_H
#define LAB_LOGIN_FLOW_H
#include <stdint.h>
typedef enum { LabQRIdle,LabQRCreating,LabQRWaiting,LabQRChecking,LabQRCompleting,LabQRStopped } LabQRPhase;
typedef enum { LabQRNoReason,LabQRConnectionLost,LabQRExpired,LabQRRejected,LabQRBackgroundExpired } LabQRStopReason;
typedef enum { LabQRNoAction,LabQRPoll,LabQRFinish,LabQRRecover } LabQRAction;
typedef struct { uint64_t revision,connection;double deadline;LabQRPhase phase;LabQRStopReason reason; } LabQRLoginFlow;
uint64_t LabQRStart(LabQRLoginFlow *flow);
void LabQRCancel(LabQRLoginFlow *flow);
int LabQRCreated(LabQRLoginFlow *flow,uint64_t revision,uint64_t connection,double now,double ttl);
int LabQRMatches(const LabQRLoginFlow *flow,uint64_t revision,uint64_t connection,LabQRPhase phase);
LabQRAction LabQRBeginCheck(LabQRLoginFlow *flow,double now,uint64_t connection);
// valid means successful upstream command, not presence of an optional status field.
// available must come from an explicit confirmed value; absent/unknown keeps waiting.
LabQRAction LabQRChecked(LabQRLoginFlow *flow,uint64_t revision,uint64_t requestConnection,uint64_t liveConnection,double now,int valid,int available);
int LabQRStop(LabQRLoginFlow *flow,uint64_t revision,LabQRStopReason reason);
double LabAuthBackgroundSeconds(const LabQRLoginFlow *flow,double now,int otherAuthPending);
LabQRStopReason LabQRBackgroundStopReason(const LabQRLoginFlow *flow,double now);
#endif
