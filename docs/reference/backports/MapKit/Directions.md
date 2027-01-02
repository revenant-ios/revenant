# MKDirections on iOS 6: where a route comes from

## Where the request goes

By default the backport sends no request. `MKDirections` (`frameworks/Backports/src/MapKit/MKDirections7.m`) reads the routing
server from the application's own Info.plist, under the key `RevenantDirectionsServer`. The value must be an `https` URL with a
host. Without that key, `calculateDirectionsWithCompletionHandler:` and `calculateETAWithCompletionHandler:` end at once with
`MKErrorDirectionsNotFound` and a reason that says no request was sent. The start and end coordinates are put into a URL only
after that check, and they go only to the server the application named. The earlier default, a public OpenStreetMap demo
server, and the `MKREVENANT_OSRM_BASE` environment override are removed.

The system's own directions service (GeoServices, which the Maps application of iOS 6 uses) did not answer in the check of
2027-01-02 (15:11 CET). The phone was offline: `curl -sS -m 25 http://captive.apple.com/hotspot-detect.html` failed with
`curl: (28) Operation timed out after 25000 milliseconds with 0 out of -1 bytes received` (http 000), and raw-address requests
to 1.1.1.1 and 17.253.57.202 timed out the same way after 15 s. With no route, a GeoServices answer cannot be told apart from a
missing one, so the check decided nothing. The probe (`MKDirections` from the phone's own MapKit, two Berlin stations) was built
with the `revenant::apple-ios` rule for armv7 (minimum 6.0, SDK 26.2) but not sent to the phone. Until a check on a connected
phone or the emulator's network gives an answer, the backport sends no request, and the answer when no server is named is
`MKErrorDirectionsNotFound`.

## Geometry

The server's geometry is an encoded polyline (precision 5, the format OSRM returns with `geometries=polyline`), decoded by
`frameworks/Backports/src/MapKit/RevenantRouteGeometry.c`. A route step's `distance` is the great-circle length of its polyline,
summed over consecutive points (`RevenantPolylineLength`, mean Earth radius 6371008.8 m). It is not the width of the polyline's
bounding box, which is zero for a straight north-south step.

## What the tests check

- `frameworks/Backports/tests/MapKit/directions_request_test.m` compiles `MKDirections7.m` with its classes renamed, registers a
  URL protocol that counts every request, and checks that a route request without the key sends no request and ends with
  `MKErrorDirectionsNotFound`. It also checks that a route step straight north has MapKit's length. The old code sends one request
  and gives a step of zero metres, so both checks fail on it.
- `frameworks/Backports/tests/MapKit/route_geometry_test.m` checks the decoder against a known encoded polyline and a truncated one,
  and compares the length with `MKMetersBetweenMapPoints` on the Mac for a straight north polyline and a polyline across the city.
  The tolerance is 0.5%.
