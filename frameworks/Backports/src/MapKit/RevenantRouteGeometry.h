#ifndef REVENANT_ROUTE_GEOMETRY_H
#define REVENANT_ROUTE_GEOMETRY_H

#include <stddef.h>

typedef struct {
    double latitude;
    double longitude;
} RevenantRouteCoordinate;

size_t RevenantPolylineDecode(const char *encoded, RevenantRouteCoordinate *out, size_t capacity);
double RevenantPolylineLength(const RevenantRouteCoordinate *points, size_t count);

#endif
