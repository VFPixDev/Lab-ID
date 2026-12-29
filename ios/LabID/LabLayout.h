#ifndef LAB_LAYOUT_H
#define LAB_LAYOUT_H
// Shared, deterministic geometry used by UIKit and the local layout checks.
// All dimensions are points inside the controller safe area.
typedef struct { double x,y,width,height; } LabRect;
typedef struct { LabRect header,photo,qr,documents; double contentHeight; } LabIDLayout;
LabIDLayout LabIDLayoutMake(double width,double height,double documentHeight,double minimumHeaderHeight);
LabRect LabTabHitFrame(double width,double height,double bottomInset,int index);
#endif
