# Gateway

The component is [frameworks/Gateway](../../../frameworks/Gateway/README.md). Why it exists and what a reexported
framework looks like: [the gateway](../../explanation/target-architecture.md#the-gateway).

    revenant-reexport CACHE NEW_CACHE IMAGE=DYLIB... PROGRAM_BEFORE_JAILBREAK...

| Argument | What it is |
| --- | --- |
| `CACHE` | the armv7 shared cache of the device; it is only read |
| `NEW_CACHE` | the cache to write; the file must not exist |
| `IMAGE=DYLIB` | the install name of a framework in the cache, and the install name of the on-disk library it should reexport; one for each framework |
| `PROGRAM_BEFORE_JAILBREAK` | the full path, inside the cache's own root, of a program that `launchd` runs before the jailbreak turns off code-signing enforcement; at least one is required |

For each `PROGRAM_BEFORE_JAILBREAK`, the program walks its `LC_LOAD_DYLIB`/`LC_LOAD_WEAK_DYLIB`/`LC_REEXPORT_DYLIB`/
`LC_LOAD_UPWARD_DYLIB` load commands into the cache and back out again, marking every image this reaches as an early
image. `IMAGE=DYLIB` for an early image is refused: a changed page of an image `launchd` loads before the jailbreak
can stop the boot, since the kernel enforces that page's signature before anything can turn enforcement off.

For an image that is not early, the program finds its Mach-O header inside the cache, requires enough zero bytes
right after its existing load commands, and writes one `LC_REEXPORT_DYLIB` command there naming `DYLIB`. Nothing
else in the cache moves: no segment grows, no image's link-edit data shifts, and every other image keeps its exact
bytes — the program itself verifies this for every early image's header page before it exits, and the whole copy is
otherwise identical to `CACHE` outside the headers it was asked to change.

    revenant-retarget [--watch] [--except PREFIX] SYSTEM_VERSION_PLIST LIBRARY=REPLACEMENT... FILE_OR_FOLDER...

| Argument | What it is |
| --- | --- |
| `--watch` | go over the folders inside one folder, then wait: a folder that is added, or whose own entries change, is gone over again; the program does not end |
| `--except PREFIX` | leave alone a program that names a library whose path starts with `PREFIX`; the package gives the folder of revenant's own libraries, because a program built with them already has the additions |
| `SYSTEM_VERSION_PLIST` | `/System/Library/CoreServices/SystemVersion.plist` of the running system; a program whose load commands name an SDK no newer than its `ProductVersion` is left alone |
| `LIBRARY=REPLACEMENT` | the library name to replace in a program's load commands, and the name to write; the new name must fit in the place of the old one |
| `FILE_OR_FOLDER` | the programs to change; a folder is searched, a link is followed only when it is named here, files that are no Mach-O are skipped |

It prints the path of each program it changed. A program it cannot read or change is named on standard error and left as it
was, the others are still changed, and the exit status is 1. An encrypted
program from the App Store is refused: whether iOS still starts it after the change is not known. Swapping both sides of every `LIBRARY=REPLACEMENT` undoes the change.

| Target | What it is |
| --- | --- |
| `revenant-reexport`, `revenant-retarget` | the programs for the device |
| `reexport-host`, `retarget-host` | the same programs for the Mac |
| `<Name>Gateway` | one Backports library built for the gateway: what it defines carries Apple's names (`frameworks/Backports/gateway.lua`) |
| `<Name>Umbrella` | the library an application reaches under the name of one of Apple's: it reexports Apple's library, when iOS 6 has it, and then the additions |
| `c++Umbrella` | the library that stands for `/usr/lib/libc++.1.dylib`: it reexports revenant's libc++ and then the system's, which has names the newer one dropped |

One Backports library may give names of several of Apple's libraries, and one of Apple's libraries may get names from several
Backports libraries. `frameworks/Backports/tools/gateway_list.lua` holds which gives what (`PROVIDES`), which libraries iOS 6 has
(`IN_IOS_6`) and which have names that iOS 6 keeps elsewhere (`MOVED_FROM`). The SDK decides which library a name belongs to:
linking a gateway library stops when it defines a name of an Apple library that is not in its row.

| Apple's library | Where the umbrella answers | How an application reaches it |
| --- | --- | --- |
| in iOS 6 (UIKit, CoreData) | `/usr/lib/revenant/<Name>` | `revenant-retarget` writes that name into the application |
| not in iOS 6 (CloudKit, Vision) | Apple's own path | the application's own load command finds it |

An umbrella is a target with the rule `gateway.umbrella`. Its values:

| Value | What it is |
| --- | --- |
| `gateway.stands_for` | the install name of Apple's library; its stub in the SDK gives the versions |
| `gateway.in_ios_6` | true when iOS 6 has the library, which is then reexported |
| `gateway.moved_from` | the libraries where iOS 6 keeps names that later releases moved here; they are reexported as well |
| `gateway.library` | the files with the additions; the libraries among the target's dependencies are added to it |
| `gateway.precedes` | true when the additions come before Apple's library |

`xmake deb revenant-retarget` writes the package `org.revenant.gateway`:

| Path | What is there |
| --- | --- |
| `/private/var/revenant/libexec/revenant-retarget` | the program |
| `/private/var/revenant/lib/org.revenant.gateway/` | the additions, and in `umbrellas/` the umbrella libraries |
| `/usr/lib/revenant/` | a link to the umbrella of each library iOS 6 has; a name here must be no longer than Apple's |
| `/System/Library/Frameworks/<Name>.framework/`, `/usr/lib/` | a link to the umbrella of each library iOS 6 lacks, under Apple's name |
| `/private/var/revenant/lib/org.revenant.gateway/swift/` | the gateway's own copy of the Swift runtime |
| `/usr/lib/swift/` | a link to each library of that copy, under the name an application built for iOS 12.2 or later asks for |
| `/Library/LaunchDaemons/org.revenant.gateway.plist` | the job that keeps the program on `/private/var/mobile/Applications` |

The package depends on the package of libc++, which `xmake deb` writes next to it.

The copy of the Swift runtime names the umbrella of each library iOS 6 has, as a changed application does. The runtime's
overlays reach additions of later releases, such as `UIContentSizeCategoryCompareToCategory`, `UIFontMetrics` and the newer URL
resource keys; from Apple's own library these are missing, and a program that compares two content sizes does not go on. libSystem
stays Apple's: `libswiftCore` asks it for the release, and takes parts of the Objective-C runtime that iOS 6 lacks when the answer
is a newer one. The shared package of the runtime is not changed, because a program built with revenant uses it together with
its own Backports libraries.

`launchctl` of iOS 6 loads a job that is not Apple's only when `kern.bootargs` holds `cs_enforcement_disable=1`, which the
jailbreak leaves there. The test boots the emulator with that argument; without it `launchctl` answers `no plist was returned`.

Installing it starts the job and goes over `/Applications` once. After that `dpkg` calls the package, by its trigger on that
folder, when another package has put files there; the job does not watch it, because `dpkg` writes a file there in parts.
Removing the package stops the job and gives every changed program its first library names back.

## The release an application sees

An application built with an SDK newer than the running iOS sees the release of the SDK the backports were built with:
`UIDevice.systemVersion`, `NSProcessInfo.operatingSystemVersion`, and `@available` and `#available`, which ask libSystem.
An application of iOS 6's own time sees iOS 6. The choice is made in each process from the application's own SDK version, so
no list of applications exists; its details are in [the libSystem backports](../backports/libSystem/README.md). An
application whose libraries come from an edited cache sees the newer release in UIKit and Foundation, but its `@available`
still answers for iOS 6: libSystem cannot be reached from the cache.

## What a start costs

An empty UIKit program on an iPhone 4S with iOS 6.1.3, best of a series:

| | Start | Resident |
| --- | --- | --- |
| without the gateway | 27 ms | 1384 KB |
| through the gateway, every method added at start | 126 ms | 4400 KB |
| through the gateway, a category's methods added when first asked for | 93 ms | 4168 KB |
| the same, and the URL resource keys and accessibility actions set up when first needed | 90 ms | 4100 KB |
| the same, with every Apple name reached through its umbrella | 97 ms | 4300 KB |
| the same, in a program that also links QuartzCore, whose umbrella loaded Metal | 106 ms | 4600 KB |
| `CAMetalLayer` in the UIKit additions, with or without QuartzCore | 98 ms | 4430 KB |

The umbrella of UIKit loads `libFileProviderGateway`, because Apple's own library of that name held
`NSFileProviderManager`: a program that asks for it there would not start without it. `CAMetalLayer`, which Apple's
QuartzCore holds, is in `libUIKitGateway`, so a program that links QuartzCore does not load `libMetalGateway`. The layer
asks its device for the next drawable, and a program has a device only from Metal. QuartzCore costs the same 27 ms as
UIKit alone without the gateway.

Where dyld spends the 90 ms start, from its `DYLD_PRINT_STATISTICS`:

| Part | Without | Through the gateway |
| --- | --- | --- |
| loading the images (106 and 119) | 9.1 ms | 14.3 ms |
| rebasing (49 and 71,310 places) | 0.2 ms | 6.0 ms |
| binding (7 and 7,119 places) | 0.5 ms | 4.0 ms |
| libSystem's initializer, in which the Objective-C runtime registers the classes of all images | 10.4 ms | 22.2 ms |
| the initializer of `libUIKitGateway` | | 28.1 ms |
| the initializer of `libFoundationGateway` | | 6.7 ms |
| the initializer of `libCoreFoundationGateway` | | 0.6 ms |
| the initializers of Apple's other libraries | 2.4 ms | 2.4 ms |

The two large initializers are revenant's own work; bringing them down is
[#380](https://github.com/revenant-ios/revenant/issues/380).

## Tests

| Test | Where | What it checks |
| --- | --- | --- |
| `gateway_reexport/6.0`, `gateway_reexport/6.1.3` | host | on the firmware's cache: the written copy is the same size as the original; reexporting `CoreFoundation`, an early image, is refused |
| `gateway_boot/edited` | emulator (`--tests=device`) | iOS 6.1.3 boots on a cache whose Foundation and UIKit reexport the gateway libraries; a program linked only to Apple's frameworks gets the added classes from them and the old ones from the system; its class with a resolver of its own has the added methods, and every resolver of the system reaches them; no process leaves a crash report |
| `gateway_boot/untouched` | emulator (`--tests=device`) | the same program does not start on the firmware's own cache |
| `gateway_boot/installed` | emulator (`--tests=device`) | with the package installed, the same program is moved into the applications folder as `installd` does it; its file is replaced and it then passes every check, on the firmware's own cache |
| `gateway_boot/frameworks` | emulator (`--tests=device`) | with the package installed, an iOS 10 program linked to more than 60 of Apple's frameworks starts and finds a class of each, most of which iOS 6 lacks; a `CAMetalLayer` gives a drawable once it has a Metal device, and none before |
| `gateway_boot/swift` | emulator (`--tests=device`) | with the package and those it depends on installed, a program in Swift and C++ that names its libraries as Xcode writes them starts, uses Codable, Dispatch, `UIAlertController`, content size comparison and `std::to_chars` for `double`, and has one Swift runtime loaded |
| `gateway_owners/6.0`, `gateway_owners/6.1.3` | host | on the firmware: the libraries the list says iOS 6 has are there, the others are not, and the libraries names moved from are there |
| `gateway_retarget/system_apps` | host | on the applications of iOS 6.1.3: nothing changes on their own release; on an older one only the library names and the digest of their page change; the change is undone byte for byte; `--watch` sees applications that are present, added, added again and replaced, and goes on after a damaged one; a program with revenant's own libraries is left alone, an encrypted one is refused, and a named link is followed |

`CoreFoundation` and `libSystem` cannot be reexported from the cache: `launchd` loads them before the jailbreak can act, so
any change to their header pages risks the boot. An application's own file can name them, which is what `revenant-retarget` does.
A cache that reexports the additions also needs `/private/var` mounted before the first program that uses Foundation starts.
