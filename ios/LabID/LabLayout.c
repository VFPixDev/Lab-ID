#include "LabLayout.h"
#include <math.h>

void LabAlignCard(LabIDLayout *layout,double width,double margin){
    if(!isfinite(margin)||margin<=0||!isfinite(width))return;
    double padding=layout->qr.x-margin;
    // Keep compact cards and centred tablet cards within their padding bounds.
    if(padding<10||padding>22)return;
    layout->panel.x=layout->documents.x=margin;
    layout->panel.width=layout->documents.width=width-2*margin;
}

LabIDLayout LabIDLayoutMake(double width,double height,double documentHeight,
                           double minimumHeaderHeight,double footerHeight){
    double w=isfinite(width)?fmax(0,width):0,h=isfinite(height)?fmax(0,height):0;
    double docs=isfinite(documentHeight)?fmax(68,documentHeight):80;
    double header=isfinite(minimumHeaderHeight)?fmax(0,minimumHeaderHeight):0;
    double footer=isfinite(footerHeight)?fmax(20,footerHeight):20;
    double inset=fmin(w/4,w<360?10:18);
    double side=fmax(0,fmin(380,w-4*inset)),x=(w-side)/2;
    int compact=h<side+fmax(64,header)+docs+footer+130;
    double gap=compact?12:18,photo=fmin(side,compact?52:64);
    double headerHeight=fmax(photo,header);
    double documentsGap=compact?18:28;
    double panelHeight=inset+headerHeight+gap+side+12+footer+14;
    double top=fmax(compact?8:16,floor((h-panelHeight-documentsGap-docs)/2));
    LabIDLayout l={0};
    l.header=(LabRect){x,top+inset,side,headerHeight};
    l.photo=(LabRect){x,l.header.y+(headerHeight-photo)/2,photo,photo};
    l.qr=(LabRect){x,l.header.y+headerHeight+gap,side,side};
    l.footer=(LabRect){x,l.qr.y+side+12,side,footer};
    l.panel=(LabRect){x-inset,top,side+2*inset,panelHeight};
    l.documents=(LabRect){x-inset,top+l.panel.height+documentsGap,l.panel.width,docs};
    l.contentHeight=fmax(h,l.documents.y+docs+16);
    return l;
}
