# CoreLocation on iOS 6: placemark time zone, ranging and region monitoring

The backport answers four questions itself. Each answer was checked against the SDK's own documentation.

| Member | Backport | Why |
| --- | --- | --- |
| `CLPlacemark.timeZone` (`CLPlacemark+TimeZone.m`) | nil, with one log line | The SDK says the property is "the time zone associated with the placemark", nullable, and iOS 9 and later. The iOS 6 geocoder returns placemarks with no time zone, so nil is the value for a placemark without one. The backport does not derive a zone from the coordinates, because no iOS 6 API gives that. |
| `+[CLLocationManager isRangingAvailable]` (`CLLocationManager+Regions.m`) | NO | The SDK: "Determines whether the device supports ranging. If NO, all attempts to range beacons will fail." iOS 6 has no ranging API, so a device on iOS 6 cannot range. |
| `-[CLLocationManager rangedRegions]` | empty set | The SDK: the regions for which the manager "is actively providing ranging". With no ranging there are none. |
| `+[CLLocationManager isMonitoringAvailableForClass:]` | `regionMonitoringAvailable` for `CLRegion` and `CLCircularRegion`, NO otherwise | The system's own `regionMonitoringAvailable` exists on iOS 6, so the backport passes it through. `CLBeaconRegion` is an iOS 7 class, so NO is the answer for it. |

Starting and stopping region monitoring is not in the backport: the system's `startMonitoringForRegion:` and
`stopMonitoringForRegion:` of iOS 6 are used. No code changed for this reference.
