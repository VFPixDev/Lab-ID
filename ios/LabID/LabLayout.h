#ifndef LAB_LAYOUT_H
#define LAB_LAYOUT_H
// All coordinates are points inside the controller safe area.
typedef struct { double x,y,width,height; } LabRect;
typedef struct {
    LabRect panel,header,photo,qr,footer,documents;
    double contentHeight;
} LabIDLayout;
LabIDLayout LabIDLayoutMake(double width,double height,double documentHeight,
                           double minimumHeaderHeight,double footerHeight);
// Keep the QR and photo fixed while aligning the outer edges to the navigation bar.
void LabAlignCard(LabIDLayout *layout,double width,double margin);
#endif
