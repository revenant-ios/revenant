# QuartzCore constant on iOS 6

`kCARendererColorSpace` (`CARenderer.h`) is missing from the iOS 6.1.3 QuartzCore image. The generated QuartzCore skeleton
defines it with the value the constant table records from macOS, `kCARendererColorSpace`, and uses that value where the system
lacks the name (`frameworks/Backports/tools/constant-values.txt`).

`frameworks/Backports/tests/quartzcore_constants_test.lua` checks the recorded value against the macOS QuartzCore framework.
The skeleton row was checked in the generated `QuartzCore.m`; the device export was not built for this change.
