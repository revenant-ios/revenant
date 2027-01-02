# EmulatorGuest

The component is [frameworks/EmulatorGuest](../../../frameworks/EmulatorGuest/README.md).

| Program | What it does |
| --- | --- |
| `revenant-runner` | the runner: looks services up in the device's bootstrap port, spawns programs and reads the device's system information (`sysctl`, `utsname`) |
| `revenant-sblaunch` | launches an application through the launch function of SpringBoardServices, which it loads by `dlopen`, and times the launch |
| `revenant-shot` | takes the device's screen with `UIGetScreenImage` and writes it as a PNG to the path it is given |
| `revenant-installer` | answers the emulator's requests in `/private/var/revenant/install/requests`: `refresh` gives an application the host placed in `/Applications` to root, registers it with LaunchServices, removes the installation cache, restarts installd with SIGKILL so it rebuilds its maps, checks through `MobileInstallationLookup` that the application is listed, and only then posts `com.apple.mobile.application_installed`; `apps` lists installd's System or User applications (`MobileInstallationLookup`, which needs the `Lookup` SPI entitlement the program carries); `launch` runs `revenant-sblaunch`; `quit` finds the application's process by its executable's path, from installd's `Path` and `CFBundleExecutable`, with `proc_pidpath` over the process list, so two programs with the same first 16 characters of executable name are told apart; it asks BackBoardServices for the graceful termination reason that `BKSApplicationTerminationReasonIsGraceful` names (`BKSTerminateApplicationForReasonAndReportWithDescription`, reason 1, "user initiated quit"), waits three seconds while it pumps the run loop, and sends SIGKILL to that pid if it is still alive. `SBSProcessIDForDisplayIdentifier` is exported on 6.0 and 6.1.3, but calling it from the installer crashes on the emulator: the fault is a write into SpringBoardServices' own code (pc `0x366a88e8`, address `0x366a888d`), so it is not used. Evidence that the graceful request is not honoured on 6.1.3: backboardd does not act on it, the emulator log records no denial, and the target is killed only by SIGKILL, which the test verifies by process count. Whether backboardd receives the request is not visible in the emulator's log. `delete` quits the application if it runs, then removes it with `MobileInstallationUninstall` and checks that installd no longer lists it, and posts `com.apple.mobile.application_uninstalled`. installd types every application in `/Applications` as System, and the host places user applications there, so the installer counts as a user application one it refreshed (kept in `/private/var/revenant/install/applications`); any other system application is refused, and so is one that is not installed. Placement as the device does (`/private/var/mobile/Applications/<UUID>`, with Documents, Library and tmp) was tried and refused by installd: `MobileInstallationInstall` of the staged bundle returned -1 with `Error = NotEntitled` without the `Install` SPI, and with it the callback reported `Status = InspectingPackage`, `Error = PackageInspectionFailed`. A moved bundle under `/private/var/mobile/Applications` is not listed by installd after a restart either (its record is null). So placement stays in `/Applications` with the record. An application installd reports as having no container (one placed in `/Applications` has none) is removed by its path, unregistered from LaunchServices, and installd is restarted to confirm it is gone; `state` writes `front=`, `locked=` and `passcode=` to the request's `.state` file, from `SBSCopyFrontmostApplicationDisplayIdentifier` and `SBGetScreenLockStatus` of SpringBoardServices, and `front=` is empty when nothing is reported; `deb` runs `dpkg -i` when the root has dpkg |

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
| `emulate_guest/requests` | a UIKit application that sends the installer its requests from inside the device, with SpringBoard running: `state` reports the front application and the lock, `launch` starts a second application that `state` then reports as front, `quit` stops its process while a second application whose executable shares the same first 16 characters keeps running, `delete` refuses a system application and an application that is not installed and removes the second application, and `apps` no longer lists it. The case installs `revenant-installer` from this repository's sources, with its entitlements and a `postinst` that adds its launchd.conf line, as the session client does |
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
