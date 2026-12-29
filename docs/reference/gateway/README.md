# Gateway

The component is [frameworks/Gateway](../../../frameworks/Gateway/README.md). Why it exists and what the new cache looks like:
[the gateway](../../explanation/target-architecture.md#the-gateway).

    revenant-cache CACHE NEW_CACHE LIBRARY... [SYSTEM_LIBRARY=LIBRARY_NAME]...

| Argument | What it is |
| --- | --- |
| `CACHE` | the armv7 shared cache of the device; it is only read |
| `NEW_CACHE` | the cache to write; the file must not exist |
| `LIBRARY` | a library to add. Its install name is a system path, so that `ld64` records how to move its data away from its code (`LC_SEGMENT_SPLIT_INFO`) |
| `SYSTEM_LIBRARY=LIBRARY_NAME` | the install name of a system library and of the added library that completes it; one for each system library |

The program ends with an error and the reason when the cache has another layout, a library needs one that is not in the cache,
a strong import is missing, or there is no room. The code signature of the original cache is copied as it is.

Every page of `CACHE` is checked against the hashes in Apple's signature, and a page that is not Apple's ends the program.
On a running system a read of the cache's data does not return what is on the disk: the kernel slides the pages in the file's
own memory, and pages that are all zero come back with unrelated memory. The program copies the data first and then restores
the copy, because the kernel can slide a page between a check and the copy. A page counts as restored only when its hash is
the signed one. So the result on the device is the same, byte for byte, as from the firmware's file on the Mac.

| Target | What it is |
| --- | --- |
| `revenant-cache` | the program for the device |
| `revenant-cache-host` | the same program for the Mac |
| `SystemGateway`, `CoreFoundationGateway`, `FoundationGateway` | the libraries, declared in `frameworks/Backports/gateway.lua` |

| Test | Where | What it checks |
| --- | --- | --- |
| `gateway_exports/lists` | host | export lists are written and looked up by the rules of iOS 6's dyld |
| `gateway_cache/6.0`, `gateway_cache/6.1.3` | `-p iphoneos` | on the firmware's cache: no system image, byte, pointer or name changes, and every added name leads to a library that has it; an added library slides once and keeps its ready bindings; a cache as a running system returns it gives the same result, and one with a changed page is refused |
