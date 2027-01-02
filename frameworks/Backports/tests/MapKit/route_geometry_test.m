#import <MapKit/MapKit.h>
#import <math.h>
#import "RevenantRouteGeometry.h"
#import "check.h"

static double revenant_apple_length(const CLLocationCoordinate2D *coordinates, NSUInteger count)
{
    double total = 0;
    for (NSUInteger i = 1; i < count; i++) {
        MKMapPoint a = MKMapPointForCoordinate(coordinates[i - 1]);
        MKMapPoint b = MKMapPointForCoordinate(coordinates[i]);
        total += MKMetersBetweenMapPoints(a, b);
    }
    return total;
}

static double revenant_bounding_width_length(const CLLocationCoordinate2D *coordinates, NSUInteger count)
{
    MKPolyline *line = [MKPolyline polylineWithCoordinates:(CLLocationCoordinate2D *)coordinates count:count];
    MKMapRect rect = line.boundingMapRect;
    CLLocationCoordinate2D centre = MKCoordinateForMapPoint(MKMapPointMake(MKMapRectGetMidX(rect), MKMapRectGetMidY(rect)));
    return rect.size.width * MKMetersPerMapPointAtLatitude(centre.latitude);
}

static BOOL revenant_close(double ours, double apple)
{
    return fabs(ours - apple) <= 0.005 * apple;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        const char *google = "_p~iF~ps|U_ulLnnqC_mqNvxq`@";
        size_t count = RevenantPolylineDecode(google, NULL, 0);
        RevenantRouteCoordinate decoded[3];
        revenant_check(count == 3 && RevenantPolylineDecode(google, decoded, 3) == 3, "the encoded polyline decodes to three points",
                       [NSString stringWithFormat:@"%lu points", (unsigned long)count]);
        const double expected[3][2] = {{38.5, -120.2}, {40.7, -120.95}, {43.252, -126.453}};
        BOOL exact = count == 3;
        for (NSUInteger i = 0; exact && i < 3; i++)
            exact = fabs(decoded[i].latitude - expected[i][0]) < 1e-6 && fabs(decoded[i].longitude - expected[i][1]) < 1e-6;
        revenant_check(exact, "the decoded points are the ones the encoding names", @"a point differs");
        revenant_check(RevenantPolylineDecode("_p~", NULL, 0) == 0, "a truncated encoding is refused", @"it decoded");
        revenant_check(RevenantPolylineDecode("~~~~~~~~~~~~~~~~~~~~?~~~~~~~~~~~~~~~~~~~~?", NULL, 0) == 0, "a number longer than a coordinate is refused", @"it decoded");

        CLLocationCoordinate2D north[3] = {{52.50, 13.40}, {52.60, 13.40}, {52.70, 13.40}};
        double appleNorth = revenant_apple_length(north, 3);
        double oursNorth = RevenantPolylineLength((const RevenantRouteCoordinate *)north, 3);
        revenant_check(oursNorth > 0 && revenant_close(oursNorth, appleNorth), "a polyline straight north has its length, as MapKit gives it",
                       [NSString stringWithFormat:@"apple %.1f m, ours %.1f m", appleNorth, oursNorth]);

        CLLocationCoordinate2D diagonal[4] = {{52.52510, 13.36935}, {52.52211, 13.41124}, {52.50, 13.45}, {52.48, 13.50}};
        double appleDiagonal = revenant_apple_length(diagonal, 4);
        double oursDiagonal = RevenantPolylineLength((const RevenantRouteCoordinate *)diagonal, 4);
        revenant_check(revenant_close(oursDiagonal, appleDiagonal), "a polyline across the city has its length, as MapKit gives it",
                       [NSString stringWithFormat:@"apple %.1f m, ours %.1f m", appleDiagonal, oursDiagonal]);

        double boxNorth = revenant_bounding_width_length(north, 3);
        revenant_check(!revenant_close(boxNorth, appleNorth), "the bounding box width is not the length (the old step distance)",
                       [NSString stringWithFormat:@"box %.1f m against apple %.1f m", boxNorth, appleNorth]);
    }
    return revenant_finish();
}
