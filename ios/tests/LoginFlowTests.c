#include "LabLoginFlow.h"
#include <stdio.h>
#include <math.h>
static int assertions=0;
#define CHECK(x) do{assertions++;if(!(x)){fprintf(stderr,"Login assertion %d failed at line %d: %s\n",assertions,__LINE__,#x);return 1;}}while(0)
int main(void){
 LabQRLoginFlow f={0};CHECK(f.phase==LabQRIdle);CHECK(LabAuthBackgroundSeconds(&f,100,0)==0);CHECK(LabAuthBackgroundSeconds(&f,100,1)==120);
 uint64_t first=LabQRStart(&f);CHECK(f.phase==LabQRCreating);CHECK(LabAuthBackgroundSeconds(&f,100,0)==120);CHECK(LabQRCreated(&f,first,11,100,120));
 // Owner report: QR works, then a seven-second app switch. Preserve connection.
 CHECK(LabQRBeginCheck(&f,104,11)==LabQRPoll);CHECK(LabQRBeginCheck(&f,104,11)==LabQRNoAction);
 CHECK(LabQRChecked(&f,first,11,11,104.1,1,0)==LabQRNoAction);CHECK(f.phase==LabQRWaiting);CHECK(LabAuthBackgroundSeconds(&f,105,0)==115);
 CHECK(LabQRBeginCheck(&f,112,11)==LabQRPoll);CHECK(LabQRChecked(&f,first,11,11,112.1,1,1)==LabQRFinish);CHECK(LabQRMatches(&f,first,11,LabQRCompleting));CHECK(LabQRChecked(&f,first,11,11,112.2,1,1)==LabQRNoAction);CHECK(LabQRBeginCheck(&f,113,11)==LabQRNoAction);
 // A finish already authorized by the server gets bounded completion time.
 CHECK(LabAuthBackgroundSeconds(&f,230,0)==30);LabQRCancel(&f);CHECK(!LabQRMatches(&f,first,11,LabQRCompleting));CHECK(f.phase==LabQRIdle);
 // Reproduce the previous close/reconnect bug: never poll old QR on socket 12.
 uint64_t second=LabQRStart(&f);CHECK(LabQRCreated(&f,second,11,100,120));CHECK(LabQRBeginCheck(&f,112,12)==LabQRRecover);CHECK(f.reason==LabQRConnectionLost);CHECK(f.phase==LabQRStopped);
 for(int i=0;i<20;i++)CHECK(LabQRBeginCheck(&f,113+i,12)==LabQRRecover);CHECK(!LabQRMatches(&f,second,12,LabQRChecking));
 // Creating a new QR makes old create/check/finish callbacks harmless.
 uint64_t third=LabQRStart(&f);CHECK(!LabQRCreated(&f,second,11,114,120));CHECK(LabQRCreated(&f,third,12,114,120));CHECK(LabQRChecked(&f,second,11,12,114.1,1,1)==LabQRNoAction);CHECK(f.phase==LabQRWaiting);CHECK(f.connection==12);
 CHECK(LabQRBeginCheck(&f,115,12)==LabQRPoll);LabQRCancel(&f);CHECK(LabQRChecked(&f,third,12,12,116,1,1)==LabQRNoAction);CHECK(!LabQRMatches(&f,third,12,LabQRCompleting));
 // iOS expiry and an in-flight response cannot revive a stopped QR.
 uint64_t fourth=LabQRStart(&f);CHECK(LabQRCreated(&f,fourth,13,200,120));CHECK(LabQRBeginCheck(&f,201,13)==LabQRPoll);CHECK(LabQRStop(&f,fourth,LabQRBackgroundExpired));CHECK(!LabQRStop(&f,fourth,LabQRConnectionLost));CHECK(LabQRChecked(&f,fourth,13,13,208,1,1)==LabQRNoAction);CHECK(f.reason==LabQRBackgroundExpired);CHECK(LabQRBeginCheck(&f,208,13)==LabQRRecover);CHECK(LabAuthBackgroundSeconds(&f,208,0)==0);
 // Deadline stays bounded and no stale QR is completed, even with a late OK.
 uint64_t fifth=LabQRStart(&f);CHECK(LabQRCreated(&f,fifth,14,300,10));CHECK(LabAuthBackgroundSeconds(&f,309.5,0)==0.5);CHECK(LabQRBeginCheck(&f,309.5,14)==LabQRPoll);CHECK(LabQRChecked(&f,fifth,14,14,310,1,1)==LabQRRecover);CHECK(f.reason==LabQRExpired);
 uint64_t sixth=LabQRStart(&f);CHECK(LabQRCreated(&f,sixth,15,400,120));CHECK(LabQRBeginCheck(&f,401,15)==LabQRPoll);CHECK(LabQRChecked(&f,sixth,15,0,401.1,0,0)==LabQRRecover);CHECK(f.reason==LabQRConnectionLost);
 uint64_t seventh=LabQRStart(&f);CHECK(LabQRCreated(&f,seventh,16,500,120));CHECK(LabQRBeginCheck(&f,501,16)==LabQRPoll);CHECK(LabQRChecked(&f,seventh,16,16,501.1,0,0)==LabQRRecover);CHECK(f.reason==LabQRRejected);CHECK(!LabQRMatches(&f,seventh,16,LabQRCompleting));

 // Owner report: 84 seconds of background, QR still has 32 seconds left.
 uint64_t longSwitch=LabQRStart(&f);CHECK(LabQRCreated(&f,longSwitch,21,1000,120));CHECK(LabAuthBackgroundSeconds(&f,1003,0)==117);CHECK(LabQRBackgroundStopReason(&f,1087)==LabQRBackgroundExpired);CHECK(LabQRBeginCheck(&f,1087,21)==LabQRPoll);CHECK(LabQRChecked(&f,longSwitch,21,21,1087.02,1,1)==LabQRFinish);
 // If iOS expires first, report system/background, not a server-expired QR.
 uint64_t system=LabQRStart(&f);CHECK(LabQRCreated(&f,system,22,2000,120));CHECK(LabQRBackgroundStopReason(&f,2030)==LabQRBackgroundExpired);CHECK(LabQRStop(&f,system,LabQRBackgroundStopReason(&f,2030)));CHECK(LabQRBeginCheck(&f,2087,22)==LabQRRecover);CHECK(f.reason==LabQRBackgroundExpired);CHECK(LabAuthBackgroundSeconds(&f,2087,0)==0);
 // The actual QR deadline remains authoritative, including the boundary.
 uint64_t deadline=LabQRStart(&f);CHECK(LabQRCreated(&f,deadline,23,3000,120));CHECK(LabAuthBackgroundSeconds(&f,3119,0)==1);CHECK(LabQRBackgroundStopReason(&f,3119.9)==LabQRBackgroundExpired);CHECK(LabQRBackgroundStopReason(&f,3120)==LabQRExpired);CHECK(LabAuthBackgroundSeconds(&f,3120,0)==0);CHECK(LabQRBeginCheck(&f,3120,23)==LabQRRecover);CHECK(f.reason==LabQRExpired);

 double ttls[]={0,-1,NAN,INFINITY,601};for(unsigned i=0;i<sizeof(ttls)/sizeof(ttls[0]);i++){uint64_t n=LabQRStart(&f);CHECK(!LabQRCreated(&f,n,18,100,ttls[i]));CHECK(f.phase==LabQRStopped);}
 uint64_t bad=LabQRStart(&f);CHECK(!LabQRCreated(&f,bad,0,100,120));CHECK(LabAuthBackgroundSeconds(&f,NAN,1)==0);CHECK(LabAuthBackgroundSeconds(&f,-1,1)==0);
 printf("Native login flow: %d assertions passed (app switch, connection binding, expiry, cancellation, late replies and single finish)\n",assertions);return 0;
}
