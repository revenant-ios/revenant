# ImageCaptureCore constants on iOS 6

ImageCaptureCoreBackports supplies the framework's global constants that iOS 6 lacks: the 32 names listed in
`frameworks/Backports/tools/constant-values.txt` under `ImageCaptureCore`, among them `ICErrorDomain`,
`ICDeviceCanEjectOrDisconnect` and `ICTransportTypeProximity`. The library lists the framework, and the generator exports each
constant with the value recorded from macOS.

The framework's classes (`ICCameraDevice`, `ICDevice` and the rest) are not built: they talk to the camera and device
daemons, and iOS 6 has no ImageCaptureCore framework to bind them to. Their absence is the same answer as on a device
without an attached camera; the classes stay as the generated proxies.

## Checked against macOS

- `frameworks/Backports/tests/imagecapture_constants_test.lua` reads every `IC*` name of the recorded table from the macOS
  ImageCaptureCore framework and compares the value with the recorded one: 56 names agree.
- The runtime case `frameworks/Backports/tests/runtime/cases/imagecapture_constants.m` reads the 32 constants of the iOS 6.1.3
  emulator's library through `dlsym`, and compares each with the macOS value. Its negative control compares with a changed
  value and must fail.

## Only a device can check

- Whether a phone running iOS 6 reads the same string values: the emulator's answer is the library's own table.
