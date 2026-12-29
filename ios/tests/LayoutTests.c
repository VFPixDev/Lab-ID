#include "LabLayout.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
static int assertions=0;
#define CHECK(x) do{assertions++;if(!(x)){fprintf(stderr,"Layout assertion %d failed at line %d: %s\n",assertions,__LINE__,#x);return 1;}}while(0)
static int closeTo(double a,double b){return fabs(a-b)<0.001;}
int main(int argc,char **argv){
 if(argc>1){double w=atof(argv[1]),h=atof(argv[2]),d=argc>3?atof(argv[3]):84;LabIDLayout l=LabIDLayoutMake(w,h,d,1);printf("{\"width\":%.3f,\"height\":%.3f,\"photo\":[%.3f,%.3f,%.3f,%.3f],\"qr\":[%.3f,%.3f,%.3f,%.3f],\"documents\":[%.3f,%.3f,%.3f,%.3f],\"contentHeight\":%.3f}\n",w,h,l.photo.x,l.photo.y,l.photo.width,l.photo.height,l.qr.x,l.qr.y,l.qr.width,l.qr.height,l.documents.x,l.documents.y,l.documents.width,l.documents.height,l.contentHeight);return 0;}
 double screens[][2]={{320,465},{375,564},{390,702},{393,710},{414,712},{430,790},{768,906},{1024,645},{568,219}};
 for(unsigned i=0;i<sizeof(screens)/sizeof(screens[0]);i++)for(int large=0;large<2;large++){
  double w=screens[i][0],h=screens[i][1];LabIDLayout l=LabIDLayoutMake(w,h,large?208:84,1);
  CHECK(closeTo(l.qr.width,l.qr.height));CHECK(l.qr.width>=280&&l.qr.width<=380);CHECK(closeTo(l.qr.x+l.qr.width/2,w/2));CHECK(closeTo(l.photo.x,l.qr.x));CHECK(closeTo(l.header.x,l.qr.x));
  CHECK(l.qr.y>=l.photo.y+l.photo.height+12);CHECK(l.documents.y>=l.qr.y+l.qr.height+16);CHECK(l.documents.height>=(large?208:84));CHECK(l.contentHeight>=h);CHECK(l.documents.y+l.documents.height<=l.contentHeight-16+0.001);
  if(h>=620&&!large){CHECK(closeTo(l.contentHeight,h));CHECK(l.documents.y>h*0.72);}
  // Accessibility content scrolls instead of squeezing or distorting the QR.
  LabIDLayout normal=LabIDLayoutMake(w,h,84,1);CHECK(closeTo(l.qr.width,normal.qr.width));CHECK(l.qr.x>=0&&l.qr.x+l.qr.width<=w);
 }
 LabIDLayout small=LabIDLayoutMake(320,465,84,1),tall=LabIDLayoutMake(430,790,84,1);CHECK(small.contentHeight>465);CHECK(closeTo(tall.documents.y+tall.documents.height+24,790));CHECK(tall.qr.height>tall.photo.height*3);
 for(int i=0;i<2;i++){double w=i?430:390;LabRect a=LabTabHitFrame(w,83,34,0),b=LabTabHitFrame(w,83,34,1);CHECK(a.height>=44&&b.height>=44);CHECK(closeTo(a.y,b.y));CHECK(closeTo(a.x+a.width/2,w-(b.x+b.width/2)));CHECK(a.y+a.height<=49);CHECK(a.x>=0&&b.x+b.width<=w);}
 LabIDLayout noPhoto=LabIDLayoutMake(390,702,208,144);CHECK(noPhoto.header.height>=144);CHECK(noPhoto.qr.y>=noPhoto.header.y+144+12);CHECK(noPhoto.documents.y>=noPhoto.qr.y+noPhoto.qr.height+16);
 LabIDLayout invalid=LabIDLayoutMake(NAN,-1,NAN,1);CHECK(isfinite(invalid.contentHeight));CHECK(closeTo(invalid.qr.width,0));CHECK(closeTo(invalid.qr.height,0));
 printf("Native layout: %d assertions passed (9 viewports, standard/large text, square QR and tab safe area)\n",assertions);return 0;
}
