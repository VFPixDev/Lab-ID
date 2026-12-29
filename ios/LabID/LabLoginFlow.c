#include "LabLoginFlow.h"
#include <math.h>
uint64_t LabQRStart(LabQRLoginFlow *f){uint64_t n=f->revision+1;*f=(LabQRLoginFlow){.revision=n?n:1,.phase=LabQRCreating};return f->revision;}
void LabQRCancel(LabQRLoginFlow *f){LabQRStart(f);f->phase=LabQRIdle;}
int LabQRStop(LabQRLoginFlow *f,uint64_t revision,LabQRStopReason reason){if(f->revision!=revision||f->phase==LabQRIdle||f->phase==LabQRStopped)return 0;f->phase=LabQRStopped;f->reason=reason;return 1;}
int LabQRCreated(LabQRLoginFlow *f,uint64_t revision,uint64_t connection,double now,double ttl){if(f->revision!=revision||f->phase!=LabQRCreating)return 0;if(!connection||!isfinite(now)||now<0||!isfinite(ttl)||ttl<=0||ttl>600){LabQRStop(f,revision,LabQRRejected);return 0;}f->connection=connection;f->deadline=now+ttl;f->phase=LabQRWaiting;return 1;}
int LabQRMatches(const LabQRLoginFlow *f,uint64_t revision,uint64_t connection,LabQRPhase phase){return f->revision==revision&&f->connection==connection&&connection!=0&&f->phase==phase;}
LabQRAction LabQRBeginCheck(LabQRLoginFlow *f,double now,uint64_t connection){if(f->phase==LabQRStopped)return LabQRRecover;if(f->phase!=LabQRWaiting)return LabQRNoAction;if(!isfinite(now)||now<0||now>=f->deadline){LabQRStop(f,f->revision,LabQRExpired);return LabQRRecover;}if(!connection||f->connection!=connection){LabQRStop(f,f->revision,LabQRConnectionLost);return LabQRRecover;}f->phase=LabQRChecking;return LabQRPoll;}
LabQRAction LabQRChecked(LabQRLoginFlow *f,uint64_t revision,uint64_t requestConnection,uint64_t liveConnection,double now,int valid,int available){if(!LabQRMatches(f,revision,requestConnection,LabQRChecking))return LabQRNoAction;if(!liveConnection||liveConnection!=requestConnection){LabQRStop(f,revision,LabQRConnectionLost);return LabQRRecover;}if(!isfinite(now)||now>=f->deadline){LabQRStop(f,revision,LabQRExpired);return LabQRRecover;}if(!valid){LabQRStop(f,revision,LabQRRejected);return LabQRRecover;}f->phase=available?LabQRCompleting:LabQRWaiting;return available?LabQRFinish:LabQRNoAction;}
// Local watchdog follows the challenge deadline; iOS independently ends its grant.
double LabAuthBackgroundSeconds(const LabQRLoginFlow *f,double now,int otherAuthPending){
 if(!isfinite(now)||now<0)return 0;
 if(f->phase==LabQRWaiting||f->phase==LabQRChecking){double remaining=f->deadline-now;return isfinite(remaining)&&remaining>0?fmin(600,remaining):0;}
 if(f->phase==LabQRCompleting){double remaining=f->deadline-now;return isfinite(remaining)?fmin(600,fmax(30,remaining)):0;}
 return f->phase==LabQRCreating||otherAuthPending?120:0;
}
LabQRStopReason LabQRBackgroundStopReason(const LabQRLoginFlow *f,double now){return (f->phase==LabQRWaiting||f->phase==LabQRChecking)&&isfinite(now)&&now>=f->deadline?LabQRExpired:LabQRBackgroundExpired;}
