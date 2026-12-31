#ifndef RevenantSKOutline_h
#define RevenantSKOutline_h

#include <vector>

struct RevenantSKPoint {
    double x;
    double y;
};

std::vector<std::vector<RevenantSKPoint> > RevenantSKConvexPieces(const std::vector<float> &alpha, int width, int height, float threshold, double simplifyTolerance);

#endif
