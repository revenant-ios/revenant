#import <MapKit/MapKit.h>
#import <objc/message.h>
#import "check.h"

static NSUInteger revenant_requests_sent;

@interface RevenantCountingProtocol : NSURLProtocol
@end

@implementation RevenantCountingProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request
{
    revenant_requests_sent++;
    return [request.URL.scheme isEqualToString:@"https"] || [request.URL.scheme isEqualToString:@"http"];
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request
{
    return request;
}

- (void)startLoading
{
    [self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNotConnectedToInternet userInfo:nil]];
}

- (void)stopLoading
{
}

@end

static MKMapItem *revenant_item(double latitude, double longitude)
{
    MKPlacemark *placemark = [[MKPlacemark alloc] initWithCoordinate:CLLocationCoordinate2DMake(latitude, longitude)];
    return [[MKMapItem alloc] initWithPlacemark:placemark];
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        [NSURLProtocol registerClass:[RevenantCountingProtocol class]];
        Class directionsClass = NSClassFromString(@"RevenantUnderTestMKDirections");
        revenant_check(directionsClass != Nil, "the directions class is built", @"RevenantUnderTestMKDirections is missing");
        if (!directionsClass)
            return revenant_finish();

        MKDirectionsRequest *request = [[MKDirectionsRequest alloc] init];
        request.source = revenant_item(52.52510, 13.36935);
        request.destination = revenant_item(52.52211, 13.41124);
        request.transportType = MKDirectionsTransportTypeAutomobile;
        id directions = ((id (*)(id, SEL))objc_msgSend)([directionsClass alloc], @selector(init));
        directions = ((id (*)(id, SEL, id))objc_msgSend)(directions, @selector(initWithRequest:), request);

        __block BOOL answered = NO;
        __block NSError *answer = nil;
        void (^handler)(id, NSError *) = ^(id response, NSError *error) {
            answer = error;
            answered = YES;
        };
        ((void (*)(id, SEL, id))objc_msgSend)(directions, @selector(calculateDirectionsWithCompletionHandler:), handler);
        for (int i = 0; i < 100 && !answered; i++)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];

        revenant_check(revenant_requests_sent == 0, "no request leaves without the application's Info.plist routing server",
                       [NSString stringWithFormat:@"%lu requests", (unsigned long)revenant_requests_sent]);
        revenant_check(answered && [answer.domain isEqualToString:MKErrorDomain] && answer.code == MKErrorDirectionsNotFound,
                       "without a routing server the answer is MKErrorDirectionsNotFound",
                       [NSString stringWithFormat:@"answered %d, error %@", answered, answer]);

        CLLocationCoordinate2D north[3] = {{52.50, 13.40}, {52.60, 13.40}, {52.70, 13.40}};
        MKPolyline *line = [MKPolyline polylineWithCoordinates:north count:3];
        Class stepClass = NSClassFromString(@"RevenantUnderTestMKRouteStep");
        id step = ((id (*)(id, SEL, id, NSUInteger, id))objc_msgSend)([stepClass alloc], @selector(initWithPolyline:transportType:notice:), line, (NSUInteger)MKDirectionsTransportTypeAutomobile, @"");
        double ours = ((double (*)(id, SEL))objc_msgSend)(step, @selector(distance));
        double apple = MKMetersBetweenMapPoints(MKMapPointForCoordinate(north[0]), MKMapPointForCoordinate(north[1]))
                     + MKMetersBetweenMapPoints(MKMapPointForCoordinate(north[1]), MKMapPointForCoordinate(north[2]));
        revenant_check(ours > 0 && fabs(ours - apple) <= 0.005 * apple, "a route step straight north has MapKit's length, not zero",
                       [NSString stringWithFormat:@"step %.1f m, MapKit %.1f m", ours, apple]);
    }
    return revenant_finish();
}
