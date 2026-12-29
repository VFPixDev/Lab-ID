#include "LabLayout.h"
#include <math.h>
static double min(double a,double b){return a<b?a:b;}
static double max(double a,double b){return a>b?a:b;}
LabIDLayout LabIDLayoutMake(double width,double height,double documentHeight,double minimumHeaderHeight){
 double w=isfinite(width)?max(0,width):0,h=isfinite(height)?max(0,height):0;
 double margin=min(w/2,w<360?20:24),side=max(0,min(380,w-2*margin));
 double docs=isfinite(documentHeight)?max(68,documentHeight):80;
 double header=isfinite(minimumHeaderHeight)?max(0,minimumHeaderHeight):0;int hasPhoto=header>0;
 double fullMinimum=48+(hasPhoto?max(88,header)+28:0)+side+32+docs;
 int compact=h<fullMinimum;double edge=compact?16:24,photo=hasPhoto?min(side,compact?56:88):0;
 double upper=hasPhoto?(compact?12:28):0,lower=compact?16:32;
 double headerHeight=hasPhoto?max(photo,header):0;
 double minimum=edge*2+headerHeight+upper+side+lower+docs;
 double extra=max(0,h-minimum);
 // Anchor documents near the bottom; share remaining room around the QR.
 double above=hasPhoto?extra*0.42:extra*0.5,below=extra-above;
 LabIDLayout layout={0};layout.header=(LabRect){(w-side)/2,edge,side,headerHeight};layout.photo=(LabRect){(w-side)/2,edge+(headerHeight-photo)/2,photo,photo};
 layout.qr=(LabRect){(w-side)/2,edge+headerHeight+upper+above,side,side};
 layout.documents=(LabRect){(w-side)/2,layout.qr.y+side+lower+below,side,docs};
 layout.contentHeight=max(h,layout.documents.y+docs+edge);return layout;
}
LabRect LabTabHitFrame(double width,double height,double bottomInset,int index){
 double w=isfinite(width)?max(0,width):0,h=isfinite(height)?max(0,height):0;
 double bottom=isfinite(bottomInset)?max(0,bottomInset):0;
 double active=max(0,h-min(h,bottom)),target=min(44,active),column=min(w,520)/2;
 return (LabRect){(w-column*2)/2+column*(index==1?1:0),max(0,(active-target)/2),column,target};
}
