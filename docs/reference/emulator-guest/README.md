# EmulatorGuest

The component is [frameworks/EmulatorGuest](../../../frameworks/EmulatorGuest/README.md).

| Program | What it does |
| --- | --- |
| `revenant-runner` | the runner: looks services up in the device's bootstrap port, spawns programs and reads the device's system information (`sysctl`, `utsname`) |
| `revenant-sblaunch` | launches an application through the launch function of SpringBoardServices, which it loads by `dlopen`, and times the launch |
| `revenant-shot` | takes the device's screen with `UIGetScreenImage` and writes it as a PNG to the path it is given |
| `revenant-installer` | answers the emulator's requests in `/private/var/revenant/install/requests`: `refresh` gives an application the host placed in `/Applications` to root, registers it with LaunchServices, removes the installation cache, restarts installd with SIGKILL so it rebuilds its maps, checks through `MobileInstallationLookup` that the application is listed, and only then posts `com.apple.mobile.application_installed`; `apps` lists installd's System or User applications (`MobileInstallationLookup`, which needs the `Lookup` SPI entitlement the program carries); `launch` runs `revenant-sblaunch`; `deb` runs `dpkg -i` when the root has dpkg |

Package: `emulator-guest` (`revenant@emulator-guest`), which installs the four programs built from `src/guest/`. The entitlements
of `revenant-sblaunch` are in the same folder. The guest links the platform frameworks of the device (CoreFoundation,
Foundation, UIKit), so it stays in this repository and not in the toolchain.

The emulator that runs the guest is the package `emulator` in [the toolchain](https://github.com/revenant-ios/toolchain). The
emulator include of a project, `--emulate=y`, requires both. See [the emulate guide](https://github.com/revenant-ios/toolchain/blob/main/docs/guides/toolchain/emulate.md).

A Mac project without the iOS toolchain, as the emulator's application, takes `revenant@emulator-guest-release`: the same programs
for armv7 and iOS 6.0, downloaded from the release `emulator-guest-<version>` of this repository. A change to `src/guest/` that the
application needs is published as a new version, built from a commit of `main`, and added to that recipe.

## Tests on the emulator

Each case is a project in a component's `tests/emulate/<case>/`. Its test configures the project, builds its package, installs it into an
image of iOS 6.1.3 and runs it there. The cases are declared with `-p iphoneos -a armv7 --tests=device`:

    xmake test -P . 'emulate_*/*'

`xmake l -P . <component>/tests/emulate/<case>/<case>.lua 6.0+iPod4.1` runs one on another firmware, named as `--emulate_firmware` names it.
A case works in `build/scratch/emulate-<case>/`, and all share the firmware image booted in `build/scratch/emulate/`.

| Test | What it checks |
| --- | --- |
| `emulate_guest/install` | the install places the program of this build in the image |
| `emulate_guest/launchd` | a program runs under launchd and prints its probe line |
| `emulate_guest/output` | a program's stdout and stderr reach the host, from a run that ends and from one that hangs |
| `emulate_guest/fontapp` | an app that SpringBoard launches gets its system font |
| `emulate_guest/pin-leak` | a guest pins a folder from 600 short-lived threads and keeps working, with the emulator under a limit of 512 descriptors |
| `emulate_swift/classfields` | classes that store `Date`, `UUID`, `Data`, `URL` and an observation registrar have room for them, are seen by Objective-C, and take a subclass |
| `emulate_swift/classpair` | five subclasses that a Swift program makes with `objc_allocateClassPair` have the class object as their Swift metatype, not its Objective-C wrapper |
| `emulate_swift/nsdata` | a Swift program that reads an `NSData` outside its bytes gets 0, as the overlay's fallback for a release before iOS 7 answers |
| `emulate_compat/shims` | the `*at` functions of `apple-compat` keep their folder while other threads change theirs |
| `emulate_backports/baseline` | where a string, a CoreText line, run and frame land with and without `NSBaselineOffsetAttributeName` |
| `emulate_backports/tlsprobe` | the protocol versions and ciphers of the system's SecureTransport ([TLS on iOS 6.1.3](../../explanation/backports/tls-reach-ios-6.md)) |
| `emulate_backports/networktls` | a TLS listener and connection of the Network backport answer as the host's Network.framework does |

## Test on a phone

`device_guest/launch` installs a small application on the phone, launches it twice through `revenant-sblaunch`, checks that it
lives five seconds each time and leaves no crash report, and removes it with its data. It is what `xmake device check APP.ipa`
does with any application. The phone is the one `device.env` names, or `device.NAME.env` with `REVENANT_DEVICE=NAME`; without
one the test fails and says what is missing. The screen must be unlocked.

    xmake test -P . device_guest/launch
