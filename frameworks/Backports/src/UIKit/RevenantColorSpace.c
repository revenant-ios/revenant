#include <math.h>
#include "RevenantColorSpace.h"

double RevenantSRGBDecode(double component)
{
    if (component <= 0.04045)
        return component / 12.92;
    return pow((component + 0.055) / 1.055, 2.4);
}

double RevenantSRGBEncode(double linear)
{
    if (linear <= 0.0031308)
        return 12.92 * linear;
    return 1.055 * pow(linear, 1.0 / 2.4) - 0.055;
}

void RevenantDisplayP3ToSRGB(double red, double green, double blue, double *outRed, double *outGreen, double *outBlue)
{
    double lr = RevenantSRGBDecode(red), lg = RevenantSRGBDecode(green), lb = RevenantSRGBDecode(blue);
    *outRed = RevenantSRGBEncode(1.2249401 * lr - 0.2249401 * lg);
    *outGreen = RevenantSRGBEncode(-0.0420570 * lr + 1.0420570 * lg);
    *outBlue = RevenantSRGBEncode(-0.0196376 * lr - 0.0786360 * lg + 1.0982736 * lb);
}
