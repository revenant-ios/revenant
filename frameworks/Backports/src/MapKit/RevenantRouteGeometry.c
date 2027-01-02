#include "RevenantRouteGeometry.h"
#include <math.h>

#define REVENANT_EARTH_RADIUS_METERS 6371008.8

static int RevenantPolylineValue(const unsigned char **cursor, long *value)
{
    long result = 0;
    int shift = 0;
    int chunk;
    do {
        if (**cursor == 0)
            return 0;
        chunk = *(*cursor)++ - 63;
        if (chunk < 0 || chunk > 63 || shift > 25)
            return 0;
        result |= (long)(chunk & 0x1f) << shift;
        shift += 5;
    } while (chunk >= 0x20);
    *value = (result & 1) ? ~(result >> 1) : (result >> 1);
    return 1;
}

size_t RevenantPolylineDecode(const char *encoded, RevenantRouteCoordinate *out, size_t capacity)
{
    if (!encoded)
        return 0;
    const unsigned char *cursor = (const unsigned char *)encoded;
    long latitude = 0, longitude = 0;
    size_t count = 0;
    while (*cursor) {
        long deltaLatitude, deltaLongitude;
        if (!RevenantPolylineValue(&cursor, &deltaLatitude) || !RevenantPolylineValue(&cursor, &deltaLongitude))
            return 0;
        latitude += deltaLatitude;
        longitude += deltaLongitude;
        if (out && count < capacity) {
            out[count].latitude = (double)latitude / 1e5;
            out[count].longitude = (double)longitude / 1e5;
        }
        count++;
    }
    return count;
}

static double RevenantGreatCircleMeters(RevenantRouteCoordinate a, RevenantRouteCoordinate b)
{
    const double radians = M_PI / 180.0;
    double lat1 = a.latitude * radians, lat2 = b.latitude * radians;
    double dLat = (b.latitude - a.latitude) * radians;
    double dLon = (b.longitude - a.longitude) * radians;
    double h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2);
    return 2 * REVENANT_EARTH_RADIUS_METERS * asin(fmin(1.0, sqrt(h)));
}

double RevenantPolylineLength(const RevenantRouteCoordinate *points, size_t count)
{
    double total = 0;
    for (size_t i = 1; i < count; i++)
        total += RevenantGreatCircleMeters(points[i - 1], points[i]);
    return total;
}
