# Gateway

Makes a system framework answer for what iOS 6 lacks, so that an application needs to know nothing of revenant.
`revenant-retarget` changes the library names inside an installed application, so that it loads umbrella libraries that
reexport Apple's library and revenant's additions to it; the package `org.revenant.gateway` keeps it running for every
application that is installed. `revenant-reexport` writes a copy of the device's shared cache in which a framework's own
header gains a reexport of one of revenant's libraries.

- `src/`: the programs. `retarget.c` changes library names and the digests of the changed pages, `watch.c` waits for
  applications, `reexport.c` finds a framework's header, its zero padding and its set of pre-jailbreak early images and
  writes the reexport there, `support.c` holds what they share.
- `tools/package.lua`: the package's files, its launchd job and its maintainer scripts, from the libraries it depends on.
- `rule("gateway.umbrella")` in `xmake.lua`: how an umbrella library is linked; `frameworks/Backports/gateway.lua` uses it too.
- `tests/`: the host checks of both programs, and iOS 6.1.3 booted in the emulator with each of them.

The reference is in [docs/reference/gateway](../../docs/reference/gateway/README.md).
