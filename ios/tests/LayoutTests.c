#include "LabLayout.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
static int assertions=0;
#define CHECK(x) do{assertions++;if(!(x)){fprintf(stderr,"Layout assertion %d failed at line %d: %s\n",assertions,__LINE__,#x);return 1;}}while(0)
static int closeTo(double a,double b){return fabs(a-b)<0.001;}
int main(int argc,char **argv){
 if(argc>1){double w=atof(argv[1]),h=atof(argv[2]),d=argc>3?atof(argv[3]):84;LabIDLayout l=LabIDLayoutMake(w,h,d,1,20);printf("{\"width\":%.3f,\"height\":%.3f,\"photo\":[%.3f,%.3f,%.3f,%.3f],\"qr\":[%.3f,%.3f,%.3f,%.3f],\"documents\":[%.3f,%.3f,%.3f,%.3f],\"contentHeight\":%.3f}\n",w,h,l.photo.x,l.photo.y,l.photo.width,l.photo.height,l.qr.x,l.qr.y,l.qr.width,l.qr.height,l.documents.x,l.documents.y,l.documents.width,l.documents.height,l.contentHeight);return 0;}
 // The same card edge must work with both regular and wide iPhone bar margins.
 double phones[][2]={{375,16},{393,16},{402,16},{414,20},{430,20},{440,20}};
 for(size_t i=0;i<sizeof(phones)/sizeof(phones[0]);i++){
  double width=phones[i][0],margin=phones[i][1];
  LabIDLayout screen=LabIDLayoutMake(width,740,84,64,20);
  LabIDLayout before=screen;
  LabAlignCard(&screen,width,margin);
  CHECK(closeTo(screen.panel.x,margin));
  CHECK(closeTo(screen.panel.x+screen.panel.width,width-margin));
  CHECK(closeTo(screen.documents.x,screen.panel.x));
  CHECK(closeTo(screen.documents.width,screen.panel.width));
  CHECK(closeTo(screen.qr.x,before.qr.x)&&closeTo(screen.qr.width,before.qr.width));
  CHECK(closeTo(screen.photo.x,before.photo.x));
 }
 LabIDLayout compact=LabIDLayoutMake(320,465,84,64,20),tablet=LabIDLayoutMake(768,906,84,64,20);
 LabAlignCard(&compact,320,16);LabAlignCard(&tablet,768,20);
 CHECK(closeTo(compact.panel.x,10));CHECK(closeTo(tablet.panel.x,176));
 double screens[][2]={{320,465},{375,564},{390,702},{393,710},{414,712},{428,801},{430,790},{768,906},{1024,645},{568,219}};
 for(unsigned i=0;i<sizeof(screens)/sizeof(screens[0]);i++)for(int large=0;large<2;large++){
  double w=screens[i][0],h=screens[i][1];LabIDLayout l=LabIDLayoutMake(w,h,large?208:84,1,large?60:20);
  CHECK(closeTo(l.qr.width,l.qr.height));CHECK(l.qr.width>=280&&l.qr.width<=380);CHECK(closeTo(l.qr.x+l.qr.width/2,w/2));CHECK(closeTo(l.photo.x,l.qr.x));CHECK(closeTo(l.header.x,l.qr.x));
  CHECK(l.qr.y>=l.photo.y+l.photo.height+12);CHECK(l.documents.y>=l.qr.y+l.qr.height+16);CHECK(l.documents.height>=(large?208:84));CHECK(l.contentHeight>=h);CHECK(l.documents.y+l.documents.height<=l.contentHeight-16+0.001);
  CHECK(l.panel.x>=0&&l.panel.x+l.panel.width<=w);
  CHECK(l.footer.y>=l.qr.y+l.qr.height+12);
  CHECK(l.footer.y+l.footer.height<=l.panel.y+l.panel.height);
  CHECK(l.documents.y>=l.panel.y+l.panel.height+16);
  if(l.contentHeight==h)CHECK(fabs(l.panel.y-(h-l.documents.y-l.documents.height))<=1);
  if(h>=620&&!large)CHECK(closeTo(l.contentHeight,h));
  // Accessibility content scrolls instead of squeezing or distorting the QR.
  LabIDLayout normal=LabIDLayoutMake(w,h,84,1,20);CHECK(closeTo(l.qr.width,normal.qr.width));CHECK(l.qr.x>=0&&l.qr.x+l.qr.width<=w);
 }
 LabIDLayout small=LabIDLayoutMake(320,465,84,1,20),tall=LabIDLayoutMake(430,790,84,1,20);CHECK(small.contentHeight>465);CHECK(tall.qr.height>tall.photo.height*3);
 CHECK(small.qr.y+small.qr.height<=465);
 LabIDLayout noPhoto=LabIDLayoutMake(390,702,208,144,20);CHECK(noPhoto.header.height>=144);CHECK(noPhoto.qr.y>=noPhoto.header.y+144+12);CHECK(noPhoto.documents.y>=noPhoto.qr.y+noPhoto.qr.height+16);
 LabIDLayout invalid=LabIDLayoutMake(NAN,-1,NAN,1,20);CHECK(isfinite(invalid.contentHeight));CHECK(closeTo(invalid.qr.width,0));CHECK(closeTo(invalid.qr.height,0));
 printf("Native layout: %d assertions passed (10 viewports, standard/large text, square QR, panel and footer)\n",assertions);return 0;
}
