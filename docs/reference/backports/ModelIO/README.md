# ModelIO on iOS 6

ModelIOBackports supplies four ModelIO classes that iOS 6.1.3 lacks and that the SDK introduces in iOS 9: `MDLCamera`,
`MDLStereoscopicCamera`, `MDLLight` and `MDLPhysicallyPlausibleLight`. The framework is absent from the iOS 6.1.3 image, so
these classes are ours. They live in `frameworks/Backports/src/ModelIO/` (`MDLCamera.m` and `MDLLight.m`).

Not built, and left to their proxies: `MDLAreaLight`, `MDLPhotometricLight`, `MDLLightProbe` and `MDLSkyCubeTexture`. Their
results on macOS were not reproduced (see "Not built"), so the skeleton keeps its stand-ins for these four names and they
are not counted as implemented.

The oracle is ModelIO on macOS 27. The host tests compile one program twice: against the macOS framework, and against the
backport with its two classes renamed `RevenantMDL<Name>` by `tests/ModelIO/host_names.h`, in the same process. The
backport's `MDLObject` and `MDLTransform` are the macOS ones; only the classes this library defines are renamed. The
outputs must agree line for line, except the lines the test lists as known differences.

## Checks

| Test | What it compares | Result |
|---|---|---|
| `modelio_camera` | defaults, focal length and field of view relations, projection matrix, lookAt in both forms, rays, framing, stereo views and projections, bokeh kernels | 42 lines agree, 9 known differences |
| `modelio_light` | the base light, the physically plausible defaults, point falloff with its range, directional, ambient, the spot cone, and the colour from a temperature | 34 lines agree, 3 known differences |
| `backports_runtime/modelio_classes` | on iOS 6.1.3: the camera pose and its ray, the projection, the stereo offset, and a point light | passes on the emulator (`runtime run on iPhone4,1 6.1.3 in 63.8 host s, pass`) |

Negative controls, run by hand: with `MDLCamera.m` left out of the build the camera program does not link
(`_OBJC_CLASS_$_RevenantMDLCamera` is undefined). With the point falloff changed from (1 - t)^2 to (1 - t), the light program
reports its falloff lines as different.

## Cameras

Defaults match macOS: perspective projection, near 0.1, far 1000, world-to-metres scale 1, distortion and vignetting 0,
focus distance 2.5, f-stop 5.6, no aperture blades, circle of confusion 0.05, shutter interval 0, sensor 24 mm high with
aspect 1.5, enlargement (1, 1), shift (0, 0), flash (0, 0, 0), exposure (1, 1, 1), exposure compression (1, 1). The field of
view is 54 degrees, and the focal length follows from it and the sensor height (23.5513): each setter updates the other,
and changing the sensor height keeps the focal length and updates the field of view (measured).

`projectionMatrix` is the perspective matrix with the vertical field of view from the focal length and sensor height and the
horizontal scale from the aspect. Its near and far planes are the visibility distances. Setting `projection` to
orthographic does not change the matrix: macOS returns the perspective matrix in that case (measured), and so does this
backport. Enlargement and sensor shift do not change the mono projection (measured).

`lookAt:` keeps the camera's position and orients its back axis towards `position - target`, with its right axis as
`up x back` and its up axis as `back x right`. `lookAt:from:` sets the position first. The camera looks down its -z axis
(measured, including the off-axis cases).

`rayTo:forViewPort:` returns a world direction: with the sensor's half-extents at distance 1, pixel (x, y) maps to
`(2x/W - 1, 1 - 2y/H)`, so the corners and the centre are exact (measured on three pixels).

`frameBoundingBox:setNearAndFar:` moves the camera from its position along the direction away from the box centre, to a
distance `1.04999 * r / sin(fovy / 2)`, where `r` is the box's half-diagonal, and looks at the centre. This is a fit to
the macOS measurements: for boxes of half-size 1, 2 and 3 along a ray, and for fields of view of 30, 54 and 90 degrees, it
agrees to within 0.001 at the printed precision. It is not Apple's formula, which was not recovered.

The near and far planes after framing are not Apple's. macOS set near to 0.0707 in every case measured (a constant the
backport does not use) and set far to a value that this backport does not reproduce. The backport sets near to the distance
from the camera to the box centre less the radius, and far to that distance plus the radius, and `setNearAndFar:NO` keeps
the values the camera had.

`bokehKernelWithSize:` returns an 8-bit RGBA `MDLTexture` of the requested size (the backport's `MDLTexture` holds it; nothing
is missing). Measured on macOS: every texel is 0 or 255 with red, green and blue equal and alpha 255. The inside is a
disc for 0 blades and a regular polygon for N >= 3 blades, with circumradius `width / 2` (integer division), centred at
`(width/2 + 0.5, height/2 + 0.5)` in pixel coordinates, one vertex at angle 0, and pixels sampled at their centres.
Inside means strictly inside the edges. Against macOS the disc is bit-exact at sizes 33 and 64. The 5-, 6- and 8-blade
kernels differ by one or two pixels on their edges. The 3- and 4-blade kernels do not match: their area is 2% to 4% off at
size 64 (IoU 0.96 to 0.98 against macOS), so their edges are not Apple's. Non-square sizes follow the same rule with the
radius from the width. The fit is from a few sizes; macOS does not use the camera's aperture or focal length here.

## Stereoscopic camera

The default inter-pupillary distance is 63 and the eyes are offset by `ipd * 0.01 / worldToMetersConversionScale`, measured
as 0.63 at scale 1 and 630 at scale 0.001. The left view matrix translates by minus the offset and the right by plus it, in
the camera's own frame: that is the sign macOS gives (the view matrix of the left eye has a translation of -0.63). The eye
projections are the mono projection.

Not reproduced: the vergence and overlap properties have no effect on the output measured on macOS (the views and
projections did not change), so the backport stores them and does not use them. A sensor shift changes the left eye's
projection on macOS (its third column becomes 0.031 for a shift of 0.5); the backport does not (the known difference in
the camera test).

## Lights

`MDLLight` has the light type (default 0, unknown) and colour space (default `kCGColorSpaceSRGB`). Its irradiance is a mid
grey, (0.7, 0.7, 0.7, 1), for every type (measured), because the base class has no colour.

`MDLPhysicallyPlausibleLight` defaults to the spot type (3), with lumens 1000, inner cone 22.5 and outer cone 45 (both in
degrees, measured), attenuation start 1 and end 200, and a colour of (1, 0.975, 0.9895, 1). The irradiance of a point is the
colour times a factor that depends on the type:

- directional and ambient: 1 (no falloff);
- point: the falloff `(1 - t)^2` with `t = (d - start) / (end - start)` clamped to [0, 1], 1 for `d <= start` and 0 for
  `d >= end` (measured at several start and end distances);
- spot: the point falloff times a cone factor measured from the light's -z axis: 1 inside the inner angle, 0 at and beyond
  the outer angle, and linear in the angle between them (measured with inner 20 and outer 40 degrees).

Lumens do not change the irradiance (measured: 10 and 1000 give the same value).

Types 5 to 11 (linear, the area types, photometric, probe and environment) are not modelled, and their irradiance is NaN.
macOS gives NaN too for most points of the area types (measured), but not for all, so this is not Apple's answer there.

`setColorByTemperature:` integrates a Planck spectrum against the CIE 1931 fits of Wyman, Sloan and Shirley (2013), converts
to linear sRGB, normalises the largest channel to 1 and applies the sRGB transfer curve. macOS gives different values:

| Temperature | macOS | backport |
|---|---|---|
| 6500 K | 1.000 0.975 0.989 | 1.000 0.975 0.997 |
| 2700 K | 1.000 0.666 0.334 | 1.000 0.682 0.349 |
| 1000 K | 1.000 0.243 0.000 | 1.000 0.185 0.000 |

The default colour is Apple's (the measured constant above), not the temperature conversion of 6500 K.

`irradianceAtPoint:colorSpace:` returns the colour in the given space without converting the components; macOS converts.
Both methods return a `CGColorRef` that stays valid until the surrounding autorelease pool drains.

## Not built

- `MDLAreaLight`: its irradiance is NaN at many points on macOS and not a single formula we measured. The class stays a proxy.
- `MDLPhotometricLight`: the IES profile is not read. The class stays a proxy.
- `MDLLightProbe`: the spherical harmonics of an irradiance texture and the baking from a scene are not computed. The class
  stays a proxy.
- `MDLSkyCubeTexture`: the sky texels are not generated. The class stays a proxy.
- The bokeh kernel of 3 and 4 blades is approximate, as above.

## Not checked

- Framing near and far against macOS beyond the measured set, and the framing of a box that contains the camera.
- Stereo vergence and overlap under a rotated camera, and the sensor shift's effect on the eyes.
- Cameras and lights under a non-identity transform in the host test, beyond the lookAt and framing cases.
- Any run on a device: the emulator runs the runtime case only.
