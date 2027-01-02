# MKDirections on iOS 6: where a route comes from

## Where the request goes

By default the backport sends no request. `MKDirections` (`frameworks/Backports/src/MapKit/MKDirections7.m`) reads the routing
server from the application's own Info.plist, under the key `RevenantDirectionsServer`. The value must be an `https` URL with a
host. Without that key, `calculateDirectionsWithCompletionHandler:` and `calculateETAWithCompletionHandler:` end at once with
`MKErrorDirectionsNotFound` and a reason that says no request was sent. The start and end coordinates are put into a URL only
after that check, and they go only to the server the application named. The earlier default, a public OpenStreetMap demo
server, and the `MKREVENANT_OSRM_BASE` environment override are removed.

iOS 6 has a directions service of its own (GeoServices, used by its Maps application). Whether Apple's server still answers it
is not known: the phone had no network when it was checked on 2027-01-02. Until that is settled, an application that names no
server gets `MKErrorDirectionsNotFound`.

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
- `frameworks/Backports/tests/MapKit/route_geometry_test.m` checks the decoder against a known encoded polyline, a truncated one and one with an oversized number,
  and compares the length with `MKMetersBetweenMapPoints` on the Mac for a straight north polyline and a polyline across the city.
  The tolerance is 0.5%.
