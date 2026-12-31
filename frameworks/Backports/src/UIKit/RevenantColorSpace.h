#ifndef REVENANT_COLOR_SPACE_H
#define REVENANT_COLOR_SPACE_H

double RevenantSRGBEncode(double linear);
double RevenantSRGBDecode(double encoded);
void RevenantDisplayP3ToSRGB(double red, double green, double blue, double *outRed, double *outGreen, double *outBlue);

#endif
