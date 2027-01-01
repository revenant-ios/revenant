# Loading the backports

How a symbol that iOS 6 lacks resolves to a backports library, and how one `.deb` serves iOS 6 and later.

## The mechanism

- **Binding.** A two-level import names one library by ordinal, and the lookup stays inside that image and what it re-exports
  (`ImageLoaderMachOCompressed::resolveTwolevel` in dyld-210.2.3). A missing weak import binds to 0. A missing non-weak import
  stops the process: at bind for a non-lazy pointer, at the first call for a lazy one. Only a flat-namespace import searches
  every loaded image (`resolveFlat`). A loaded image that does not export a name does not satisfy an import that names another
  library.
- **Classes.** A backported class is a proxy `RevenantX`. Its symbol `_OBJC_CLASS_$_X` is an alias of the proxy's
  (`frameworks/Backports/src/revenant_alias.h`, `REVENANT_ALIAS_LINKAGE`). The proxy forwards to `objc_getClass("X")` when the
  system has X, and `attach.c` reparents it to the system class at load. Where the system has no X, the proxy's `+load` registers
  one runtime subclass of the proxy named `X`, so the public name exists on iOS 6; the binary still binds through the proxy
  symbol. `+load` runs after the proxy's superclass is realized, so the registration is not made from the image's constructor.
  One class carries the name X, and `RevenantX` is never registered twice.
- **Order of the set-up.** First the generated `define` entry fills the library's copies of the system's constants, so no other
  entry reads an empty one. Then a library sets itself up in three phases (`frameworks/Backports/src/setup.h`, `setup.c`): `load`, then
  `attach`, then `start`. A `load` entry sees the system as it is, so `instancesRespondToSelector:` answers for the system alone,
  and the entry wraps a system method only where the system lacks the feature. `attach` then adds the categories, after which the
  same question answers for the library too. A `start` entry uses what `attach` added. So a `load` entry must not exchange a system method with one of the library's own
  category methods: that method is not there yet, the exchange would be skipped. `frameworks/Backports/tests/setup_phase_test.lua`
  checks the sources for it, and `revenant_exchange` (`frameworks/Backports/src/revenant_exchange.h`) reports a failed exchange. An ordinary library runs the phases from
  its constructor, a gateway library when dyld reports its framework initialised.
- **Methods are added when they are first asked for.** libobjc of iOS 6 takes one method at a time and drops the caches of the
  class and of every subclass each time, about 0.3 ms for a method on `NSObject`. `attach` therefore only lists the categories'
  methods by name. A lookup that finds nothing asks the class's `+resolveInstanceMethod:` or `+resolveClassMethod:`, and
  `attach.c` puts itself in front of those: it adds the methods of that name and lets the lookup run again. A method the system
  has is found before anything is asked, as with a category added at once. `class_copyMethodList` shows a method only after its
  first use. Protocols, properties and the methods of a proxy are still added at start.
- **A method the system lacks has no stub.** The skeleton emits no Objective-C method. A method that nothing writes is absent
  from its class, as on iOS 6: `respondsToSelector:` answers NO, and a message raises `NSInvalidArgumentException` that names
  the selector. A method that `src/` writes in a category answers YES, because the lookup behind `respondsToSelector:` asks the
  resolver, which adds it (`frameworks/Backports/tests/runtime/cases/written_methods.m` checks both on iOS 6.1.3). A stub answered YES for a method
  that only aborted, and a constructor that registered one with `class_addMethod` could take the place of a written method
  (issue #443). `frameworks/Backports/tests/method_stubs_test.lua` fails on a built library that holds a method stub or the registration.
  No phase registers a method: a registration after `attach` would cost a `class_respondsToSelector` per method at start, about
  30 µs each (the figures below), for a method nothing writes.
- **The order of the constructors is not the cause.** On the old build, in each of the 101 libraries that had both, the
  setup constructor was an earlier initialiser than the stub registration, so the resolver was in place when the stubs
  were registered. The written methods that `frameworks/Backports/tests/runtime/cases/written_methods.m` reads were not hidden by a stub on the old
  build either. The stubs that answered were the ones for methods nothing wrote.
- **Resolvers that do not call `super`.** `NSObject`'s resolver alone is not enough: a class with a resolver of its own that
  does not call `super` would never reach it. `attach.c` wraps the four such classes of iOS 6 (`CALayer`, `CAAnimation`,
  `CABehavior`, `NSManagedObject`), and in every image outside `/System` and `/usr/lib` that names a resolver, the classes that
  define one. An image loaded later is looked at after libobjc has its classes and before its initialisers run. The `gateway_boot`
  probe checks a class of its own and every resolver of the system.
- **Protocols of a class.** The proxy adopts the protocols that the SDK's `@interface X` lists, with
  `REVENANT_ALIAS_ADOPTS(X, NSCopying, ...)` after its `REVENANT_ALIAS_STATE`. Its `+load` adds them to the runtime subclass,
  because `class_conformsToProtocol` does not look at superclasses. Swift's generic requirements ask `conformsToProtocol:`, so a
  class without its protocols fails them. `frameworks/Backports/tests/alias_protocols_test.lua` runs the macro on the host, and
  `alias_adoption_test.lua` checks that every `REVENANT_ALIAS_ADOPTS` in `src/` reached the proxy's class in the built library.
- **Wrappers of a system method.** A binary that binds through the proxy does not message the system class. The methods the
  proxy declares that the system also implements keep the proxy's method entries, and `attach.c` (`revenant_adopt_methods`)
  points each at the system's implementation as it is when the constructor runs. A wrapper that a Backports constructor installs
  later with `method_setImplementation` on the system's method is therefore not reached by the proxy's callers. A wrapper is
  installed with `REVENANT_ALIAS_WRAP(X, selector, wrapper)` (`revenant_alias.h`), which sets the system method and the proxy's
  own entry and returns the system implementation.
- **Which class a recompiled library binds.** The Backports export `_OBJC_CLASS_$_X` for a class the iOS 6 cache has as well as
  for one it lacks, and they come first in the link. The translator therefore moves the binds of the classes the cache has to the
  system library after the link ([library mode](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/library-mode.md) gives the rules). At load `attach.c` adds
  to the system class the methods, protocols and properties the proxy has and the system class lacks, and reparents the proxy under
  the system class when the proxy has no instance variables.
- **Categories on a class that has a proxy.** A translated library attaches its categories with libobjc to the class its symbol
  names. The Backports carry the dictionary selectors that the Swift overlay needs as a category of their own
  (`NSDictionary+SwiftOverlay.m`), which `attach.c` adds to the system class. The table of the private selectors the overlay
  uses is [the Swift Foundation selectors](../reference/backports/Foundation/SwiftOverlaySelectors.md).
- **A source that implements a class** takes it out of the skeleton, so the library no longer exports `_OBJC_CLASS_$_X` for it.
  A library translated against an earlier build binds that symbol strongly and fails at load; it has to be translated again.
  `alias_adoption_test.lua` checks that the built library exports no such symbol.
- **Consumers.** Native apps link the Backports libraries of their build (`backport_libraries` and `provided_libraries` in
  `toolchain:modules/revenant/apple/platform.lua`) and require the package `org.revenant.backports`, which `xmake deb -P .` writes
  (`toolchain:modules/revenant/apple/backports_package.lua`). Recompiled apps are relinked against `BACKPORTS_DIR` with
  `-Wl,-dead_strip_dylibs` ([`recompiler/tools/translate.lua`](https://github.com/revenant-ios/recompiler/blob/main/tools/translate.lua)). The Backports come before the stock frameworks, so iOS 7+ classes
  bind from them, and dead stripping keeps only the libraries an image uses. The relink is gated on `BACKPORTS_DIR`. A framework the
  target lacks, such as WebKit for `WKWebView`, is linked weakly, so the image loads and faults only when that API is called.
- **Notifications.** The UserNotifications classes are in `UserNotificationsBackports`, not `UIKitBackports`, so an app that uses
  them links that library too; its package is the same `org.revenant.backports`.

## What a start costs

Measured on an iPhone 4S with iOS 6.1.3. A program that links only the libraries it names, with an empty `main`, was started
40 times per series, in three series alternating between the builds. Each figure is the minimum and the median of the 120
starts, from spawn to exit, in milliseconds.

| Program | Before | After the handle cache | After `RTLD_FIRST` | Without method stubs |
| --- | --- | --- | --- | --- |
| `UIKitBackports` alone | 960 / 968 | 792 / 797 | 474 / 478 | 224 / 228 |
| `FoundationBackports` alone | 187 / 188 | 111 / 113 | 94 / 96 | 62 / 62 |
| the 16 ordinary libraries in one ObjC program (`SceneKit`, `CoreSpotlight`, `AVFoundation`, `Metal`, `UIKit`, `Foundation` and their dependencies) | 1763 / 1771 | 1559 / 1564 | 820 / 824 | 382 / 383 |

The last column was measured in a run of its own, three series of 40 starts that alternated with the libraries of the column
before it; those gave 475 / 479, 95 / 96 and 817 / 821 ms there. An empty C program starts in 6.5 ms.

Three changes made this. The first keeps a failed `dlopen` of an image that the system lacks with the handles, so each global of
that image stops retrying it (about 170 ms of the `UIKitBackports` start). The second opens the handles with `RTLD_FIRST`.
The third removes the method stubs (below).
A `dlsym` on a plain handle searches the image and everything it depends on; for UIKit that is hundreds of images, so each name
the system lacks cost about 0.5 ms. With `RTLD_FIRST` the search is the image and its re-exports, about 0.05 ms per miss
(measured on the phone: UIKit 0.49 ms to 0.045 ms, Foundation 0.14 to 0.043, CoreImage 0.32 to 0.04).

The change is equivalent only if no name the deep search finds lives in a dependency that is not re-exported. The check was
made on the phone for every name the generated skeletons look up, 13911 globals and functions in 132 images: each name was
looked up through a plain handle and an `RTLD_FIRST` handle in one process, and both gave the same address for each of them.
5434 names are on iOS 6.1.3, and none differs. The generator therefore needs no image change here; a name that differed would
get the image that holds it on the release.

The registration of the stubs was the largest single part of the start of `UIKitBackports`: on an iPhone 4S with iOS 6.1.3 it
took about 207 ms of the 478 ms a `UIKitBackports`-only program needs, and about 37 ms in `FoundationBackports`, about 30 µs a
stub (one `class_respondsToSelector` each). The method stubs are no longer generated, so that part is gone. The phase
figures of `UIKitBackports` are about 54 ms for its `load` entries and about 14 ms for its `start` entries; the earlier
figure of 92 ms for the start entries is not right.

Where `define` (copying the system's globals) still goes, from timed probes after `RTLD_FIRST`:

| Part | Time |
| --- | --- |
| `define` of `UIKitBackports`, `GraphicsBackports`, `FoundationBackports`, the rest | about 36, 48, 17, 8 ms |
| the `dlsym` misses of the UIKit process: 1390 names the system lacks | about 69 ms, 0.05 ms each |
| the `dlopen` of images that are not loaded yet (MapKit for one global: 15 ms) | about 31 ms |
| the `start` entries of `UIKitBackports` | about 14 ms |
| `attach` of all the libraries | about 11 to 35 ms |

The `dlsym` miss is about 50 microseconds, not the few microseconds of a trie walk; the rest of the call is not measured. The
`dlopen` of a framework that is not yet loaded is the cost of the copy itself. The nine hooks that another branch moves from
`load` to `start` are 6.4 ms in all: the six in `UIKitBackports` 4.8 ms (`revenant_table_prefetch_enabled15_installer`
1.0 ms, `revenant_install_refresh_host` 0.9 ms, `revenant_asset_catalog_images` 0.8 ms, `revenant_install_inherited_animation_duration9`
0.8 ms, `revenant_install_indicator_insets13` 0.7 ms, `revenant_install_self_sizing` 0.6 ms) and the three in `AVFoundationBackports`
1.6 ms. Moving them changes nothing in this total.

The largest `start` entries of `UIKitBackports` are `revenant_layout_manager7` (8.9 ms, `NSLayoutManager+Text7.m`),
`RevenantArmCustomActions` (5.6 ms, `UIAccessibilityCustomAction.m`), `revenant_document_progress9` (2.9 ms),
`revenant_install_swipe_actions` (2.7 ms, `UITableView+SwipeActions.m`), `revenant_install_bar_appearance_tracking` (2.3 ms),
`revenant_trait_definitions17` (1.6 ms), `revenant_trait_kinds10` (1.4 ms), the key command installer (1.4 ms), the split view
collapse installer (1.4 ms) and the scene observer (1.4 ms). In the source, most of them send messages to classes with a class
receiver (`[NSLayoutManager class]`, `[UIDocument class]`, `[UISceneHost class]`, and so on), which is what realises and
initialises the class at load. That is a static reading of the sources, not a count of `+initialize` calls at run time.
Each is small alone; together they are the cost #380 describes, and an application that shows a window pays most of them anyway.

The `attach` phase is not where the time goes: the alias scan, the release lookups, the method adoption, the
`class_addMethod` calls and the property copies each take 0.6 ms or less in `UIKitBackports`, so `attach.c` is unchanged.

## Swift overlays

A Swift overlay defines the public Swift API of a backported framework: classes, structs, enums and protocol conformances. The
overlays are Swift sources under `frameworks/Backports/src/`, for example `src/Network/NWPathMonitor.swift`.

An overlay implements its API in Swift over the backport's own C and Objective-C layers, on every release, including a release
that ships the same module. It does not defer a Swift symbol to the system's, and it does not forward a symbol to a renamed copy
of its own. `NWPathMonitor` reads reachability from `SCNetworkReachability` on every release.

A Swift value type's layout and witness tables belong to the module that defines it. The backport's `NWPath` and the system's
`NWPath` are different types even when the name and the signature match, so a call that forwards one to the other mixes two
representations. Each dynamic library has its own namespace under two-level namespaces, and an app binds each symbol to the
library it was linked with, so the two modules do not collide.

- The `BACKPORT_IMPL` forwarders apply to C functions and data constants, not to Swift symbols.
- A C function that Apple declares as returning an owned object (`NW_RETURNS_RETAINED`, `OS_OBJECT_RETURNS_RETAINED`) is
  defined with `BACKPORT_RETAINED`. `BACKPORT_IMPL` gives the definition another name, so it does not inherit Apple's
  declaration, and without the mark the application releases an object it was never given. `backports/owned_results` compares
  every definition with the SDK.
- A comparison of an overlay with the system's Swift exports on iOS 12 or later measures coverage, not forwarding targets. The
  mangled names of two compilers differ in their details (`$S` and `$s` prefixes, witness-table names), so a raw set difference
  overstates the gap.
- A gap in an overlay is closed in the overlay, not by pointing an app at the system's symbol.
- No check reads the overlays for forwarding; a new overlay symbol is checked against this section in review.

## What is built and what is not

- Built: the proxies and wrappers above, the translator's binds of classes the cache has, the `attach.c` runtime attachments, and
  the rebind tool for a prebuilt image ([rebind guide](https://github.com/revenant-ios/toolchain/blob/main/docs/guides/toolchain/rebind.md)), which rewrites the ordinals of an image and adds
  the load command of the Backports library that exports the symbol.
- Deferral to the system's definition at run time: built for generated C functions and globals. A typed forwarder tail-calls the
  system's symbol, looked up in the system image's handle (`dlsym`), and a global takes the system's value at load. It is tested on a
  host with a fake system image, not on a device. A C function or global that `src/` implements links from `src/` and shadows the
  system's; a Swift stub has no forwarder.
- Not built: a Swift forwarder, and a real-path install of an absent framework (Metal).
- Not measured on a device: the load order and the failure of a missing non-weak symbol at launch or at first call, the native load
  set and its resident size, C shadowing on iOS 7 and later, and whether a Metal load command is left in a translated binary built
  with a weak Metal framework.
