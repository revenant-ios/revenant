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

| Target | What it is |
| --- | --- |
| `revenant-reexport` | the program for the device |
| `reexport-host` | the same program for the Mac |
| `FoundationGateway`, `UIKitGateway` | the libraries actually reexported, declared in `frameworks/Backports/gateway.lua` |

| Test | Where | What it checks |
| --- | --- | --- |
| `gateway_reexport/6.0`, `gateway_reexport/6.1.3` | host | on the firmware's cache: the written copy is the same size as the original; reexporting `CoreFoundation`, an early image, is refused |
| `gateway_boot/edited` | emulator (`--tests=device`) | iOS 6.1.3 boots on a cache whose Foundation and UIKit reexport the gateway libraries; a program linked only to Apple's frameworks gets the added classes from them and the old ones from the system; no process leaves a crash report |
| `gateway_boot/untouched` | emulator (`--tests=device`) | the same program does not start on the firmware's own cache |

`CoreFoundation` and `libSystem` cannot be reexported this way: `launchd` loads them before the jailbreak can act, so
any change to their header pages risks the boot. `frameworks/Backports/gateway.lua` builds a `CoreFoundationGateway`
and a `SystemGateway` library as well, but nothing reexports them into a cache; they exist for a future gateway that
does not depend on editing the shared cache before the jailbreak runs.
