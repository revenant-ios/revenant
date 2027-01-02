# URL on iOS 6: the percent-encoded accessors and the file path initialiser

The Foundation of iOS 16 added `URL.host(percentEncoded:)`, `user(percentEncoded:)`, `password(percentEncoded:)`,
`path(percentEncoded:)`, `query(percentEncoded:)` and `fragment(percentEncoded:)`, and `URL(filePath:directoryHint:relativeTo:)` with
`URL.DirectoryHint`. The Foundation overlay of this port is the Swift 5.4 one plus
`frameworks/SwiftRuntime/src/swift-runtime/overlay/Foundation/URLPercentEncoded.swift`, which adds them. They are iOS 16 members,
so an application calls them under `#available(iOS 16.0, *)`.

The accessors split `absoluteURL.absoluteString` as RFC 3986 does (scheme, authority with user information, host and port, path,
query, fragment) and decode percent-escapes themselves. They do not go through `URLComponents`: the host's `URLComponents`
keeps the brackets of an IPv6 host and decodes punycode, which `URL.host` does not, and the NSURLComponents of iOS 6 is a backport
with a behaviour of its own. `percentEncoded: true` returns the component as written (an IP literal without its brackets);
`false` returns it percent-decoded, nil for an invalid UTF-8 sequence and an empty path for `path`. An empty host is nil unless user
information or a port is present. The initialiser decides whether the path is a directory itself, as the system's does (`isDirectory` and `notDirectory` as
named, `inferFromPath` by the trailing slash, `checkFileSystem` by `lstat` and the trailing slash for a path that is not there; an empty path is
the current directory), strips trailing slashes, and calls `NSURL(fileURLWithPath:isDirectory:relativeTo:)` (the system's `fileURLWithPath:isDirectory:relativeToURL:`,
which no backport replaces), anchored at the current directory for a relative path. It does not call the Swift `URL(fileURLWithPath:isDirectory:relativeTo:)`, whose
Swift availability is iOS 9 and which the lowering does not touch.

## Checked

`frameworks/SwiftRuntime/tests/swift-runtime/url_percent_encoded_test.lua` compiles the overlay with its names changed on the host,
runs the same program (`frameworks/SwiftRuntime/tests/swift-runtime/Foundation/url_percent_encoded/main.swift`) against the host's `URL` and against ours, and requires identical output for the ASCII URLs with a scheme in
`frameworks/SwiftRuntime/tests/swift-runtime/url_components/corpus.txt` (the set a CoreFoundation `NSURL` can represent), for eleven percent-encoded hosts and
credentials, and for the initialiser with the default, the four hints and a base directory, over a set of paths.

Not covered: a URL string with non-ASCII characters. An iOS 6 `NSURL` cannot be made from one, so the accessors never see one there;
the host's `URL` converts such a host to punycode when it is parsed, which has no counterpart in the accessors. No test on a device covers the accessors.

## URLComponents.encodedHost and the encodingInvalidCharacters initialisers

The Foundation of iOS 16 added `URLComponents.encodedHost` (`NSURLComponents.encodedHost`), and the Foundation of iOS 17 added
`URL(string:encodingInvalidCharacters:)` and `URLComponents(string:encodingInvalidCharacters:)`. The Swift 5.4
overlay has none of them, so code that names one does not compile, even under `#available(iOS 16.0, *)`.

`frameworks/SwiftRuntime/src/swift-runtime/overlay/Foundation/URLComponentsEncoded.swift` adds the Swift members as thin calls: `encodedHost` reads and writes the
`NSURLComponents` property through the struct's own handle, and the two initialisers call the Objective-C ones. The Objective-C side is in
`frameworks/Backports/src/Foundation`: `NSURLComponents.m` gives `encodedHost` (the host as the components hold it: the IDNA form of an international host,
the percent-encoded text otherwise) and a setter that validates the host the way `setPercentEncodedHost:` does, and `NSURLComponents+Encoding17.m` gives the
initialisers. Both initialisers run `RevenantURLParser.m`, which is the RFC 3986 parser of swift-foundation: `RFC3986Parser.parse` with the allowed-character masks of the
components for `encodingInvalidCharacters:YES`, with its `compatibilityParse` fallback (the heuristics of the old parser) for `NO`. The scheme decides how the
host is written: the schemes that the Foundation of iOS 17 lists (`tel`, `facetime`, `imap`, `addressbook` and the others) keep a percent-encoded host, every other
scheme converts a non-ASCII host through ICU's UTS 46 (`uidna_nameToASCII`, read with `dlopen` and `dlsym` from `/usr/lib/libicucore.dylib`, present on iOS 6.1.3),
and an ASCII character that a host cannot hold gives nil. With `NO` a stray `%`, a `#` in a fragment and a second colon in the user information are rejected;
with `YES` they are escaped (an existing `%XX` stays). The port is read as swift-foundation reads it: digits, or for `addressbook` the text up to the path.
`NSURLComponents.string` returns the string the parser accepted until a setter changes the components. `NSURL+Encoding17.m` runs the layer of the NSURL initialiser
(`revenant_url_nsurl`), which is a different algorithm over the same masks: a user information with a colon, a scheme that is not valid is read as a relative path,
a host with `[` is rejected, and a non-ASCII host of a web scheme is converted by ICU with its output taken as it comes (a no-break space becomes a space, a
fullwidth `@` an `@`), the ASCII characters as written being the ones that are checked. The object is made with `CFURLCreateWithBytes`, the one system call that
accepts a host with a space; `revenant_url_reference(string, base)` is the form with a base URL that the markdown backport uses.

## URL's directory properties

`frameworks/SwiftRuntime/src/swift-runtime/overlay/Foundation/URLDirectories.swift` adds `URL.homeDirectory`, `homeDirectory(forUser:)`, `temporaryDirectory`, `cachesDirectory`, `applicationSupportDirectory`,
`libraryDirectory`, `documentsDirectory`, `desktopDirectory`, `downloadsDirectory`, `moviesDirectory`, `musicDirectory`, `picturesDirectory`,
`sharedPublicDirectory`, `applicationDirectory`, `userDirectory` and `currentDirectory()` (iOS 16). Each is `NSSearchPathForDirectoriesInDomains` for the user domain (the local domain for the application
and user directories), `NSHomeDirectory`, `NSTemporaryDirectory` or the current directory path, as a directory URL.

## Checked on the host

`url_percent_encoded_test.lua` also compares the directory properties and `homeDirectory(forUser:)` for the current user, `root` and a
name that does not exist, identical to the host's. The swift-runtime recipe (`packages/s/swift-runtime/xmake.lua`) builds these overlay files. Without the members a caller fails to
compile with `value of type 'URLComponents' has no member 'encodedHost'`.

Not covered: no test runs a Swift program that calls the Swift members. The `URL.appending(path:)`, `appending(component:)`, `appending(components:)`, `appending(queryItems:)` and `append(...)` family (iOS 16) is not
provided.

## Resource values of the keys iOS 6 lacks

iOS 6 has the names of the URL resource keys of iOS 8 to 17 and answers none of them, so `URLResourceValues` has nil for them. The
library answers every key of `NSURL.h` that iOS 6 lacks and that a local file or volume can answer, through
`-getResourceValue:forKey:error:`, `-resourceValuesForKeys:error:`, `-setResourceValue:forKey:error:` and `-setResourceValues:error:` (the
protection class only, `NSURLFileProtectionKey`), `CFURLCopyResourcePropertyForKey` and `CFURLCopyResourcePropertiesForKeys`. The enumerators with
`includingPropertiesForKeys:` return URLs that answer them the same way. `removeCachedResourceValueForKey:` and `setTemporaryResourceValue:forKey:`
apply to them as to the system's keys.

The sources are `frameworks/Backports/src/Foundation/RevenantResourceValues.m` (the values, from `getattrlist`, `statfs`, `lstat`, `listxattr`,
`F_GETPATH`, `F_GETPROTECTIONCLASS` and `F_SETPROTECTIONCLASS`, and the content type from `UTTypeCreateAllIdentifiersForTag`), `NSURL+ResourceValues.m`
(the four `NSURL` methods) and `CFURLResourceValues.m` (the two CoreFoundation functions). A key answers through the CoreFoundation cache first, which holds the system's own answer for a key the system knows and any value that
`setTemporaryResourceValue:forKey:` set. The library computes a value only when that gives none, so on a system that knows the key the
answer is the system's. The system's original methods are called
through their saved implementations and `dlopen`ed CoreFoundation, so a call that names an old key runs the system's code and nothing else.

| Key | Answer for a local file or volume |
| --- | --- |
| `NSURLIsApplicationKey` | `YES` for a file or folder whose extension is `app` and that is not a symbolic link (the rule measured on macOS for `.app` files and folders, a symbolic link, `Named` with an `APPL` plist and `.framework` folders) |
| `NSURLCanonicalPathKey` | the path of the item with the folder resolved by `F_GETPATH` and the final component kept, so a symbolic link is not followed (`/tmp` stays `/tmp`) |
| `NSURLContentTypeKey` | `public.symlink`, `public.volume` for a mount point, a bundle type for a folder whose extension has one (`com.apple.application-bundle`, `com.apple.framework`), `public.folder`, the file type of the extension (`com.apple.application-file` for an `app` file, `public.plain-text`) or `public.data` |
| `NSURLFileIdentifierKey`, `NSURLFileContentIdentifierKey` | the file id (`ATTR_CMN_FILEID`); the content identifier is the clone id (`ATTR_CMNEXT_CLONEID`), the file id when the attribute is absent |
| `NSURLGenerationIdentifierKey` | 12 bytes: the file id and then the generation count (`ATTR_CMN_GEN_COUNT`), both little endian; nil on iOS 6, whose kernel has no such attribute (the bit is the named-attribute count there) |
| `NSURLDocumentIdentifierKey` | `ATTR_CMN_DOCUMENT_ID`, nil when it is zero or absent, which it is on iOS 6 |
| `NSURLAddedToDirectoryDateKey` | `ATTR_CMN_ADDEDTIME`, nil when the volume does not record it (the iOS 6 kernel does not) |
| `NSURLMayShareFileContentKey` | `YES` when the clone reference count is above one (`ATTR_CMNEXT_CLONE_REFCNT`) |
| `NSURLMayHaveExtendedAttributesKey` | `listxattr` on the link itself is not empty |
| `NSURLIsPurgeableKey` | `NO`: HFS+ has no purgeable files |
| `NSURLIsSparseKey` | a regular file whose allocated blocks are fewer than its size |
| `NSURLDirectoryEntryCountKey` | `ATTR_DIR_ENTRYCOUNT` of a folder that is not a symbolic link, nil otherwise |
| `NSURLFileProtectionKey` | the class from `F_GETPROTECTIONCLASS` on the link itself (1 Complete, 2 CompleteUnlessOpen, 3 CompleteUntilFirstUserAuthentication, 4 None), nil for none; set with `F_SETPROTECTIONCLASS` |
| `NSURLVolumeTypeNameKey`, `NSURLVolumeMountFromLocationKey` | `f_fstypename`, and `f_mntfromname` without `/dev/` |
| `NSURLVolumeSubtypeKey` | `ATTR_VOL_FSSUBTYPE`, 0 when absent |
| `NSURLVolumeIsRootFileSystemKey` | `MNT_ROOTFS` in `f_flags` |
| `NSURLVolumeSupportsCompressionKey`, `FileCloningKey`, `SwapRenamingKey`, `ExclusiveRenamingKey` | the `VOL_CAP_FMT_DECMPFS_COMPRESSION`, `VOL_CAP_INT_CLONE`, `VOL_CAP_INT_RENAME_SWAP` and `VOL_CAP_INT_RENAME_EXCL` bits of `ATTR_VOL_CAPABILITIES`; an HFS+ volume of iOS 6 has none of them, so `NO` |
| `NSURLVolumeSupportsImmutableFilesKey`, `AccessPermissionsKey` | the negation of `VOL_CAP_FMT_NO_IMMUTABLE_FILES` and `VOL_CAP_FMT_NO_PERMISSIONS`: `YES` on HFS+ |
| `NSURLVolumeSupportsFileProtectionKey` | `MNT_CPROTECT` in `f_flags`, the kernel's statement that the volume supports content protection; the emulated iOS 6 volume lacks it and refuses `F_SETPROTECTIONCLASS` |
| `NSURLVolumeIsEncryptedKey` | `NO`; no volume attribute of the kernel reports it |
| `NSURLVolumeAvailableCapacityForImportantUsageKey`, `...ForOpportunisticUsageKey` | `f_bavail` times `f_bsize`, which is what HFS+ can give (no purgeable space) |
| `NSURLUbiquitousItem...` and `NSURLUbiquitousSharedItem...` keys (downloading status, errors, request, container name, excluded from sync, shared, permissions, role, editor and owner names) | nil, with no error and also for a missing file, as macOS answers for a file that is not in iCloud |

Not answered: `NSURLThumbnailDictionaryKey` (deprecated in iOS 15; it has no value that a local file gives on iOS 6).

Not settled, and the reason each is so:

- The iOS 6 kernel has no generation count, document id, added date or clone id attribute. The `FSOPT_ATTR_CMN_EXTENDED` option of `getattrlist` is
  refused there (`EINVAL`), so those keys are nil on iOS 6 (the clone id falls back to the file id). Apple's answer on HFS+ is not measured.
- `NSURLVolumeIsEncryptedKey` is `NO` on every volume: the kernel has no encryption state for a volume, and the answer is the one Apple gives for
  an HFS+ volume on the measured host. It is the only answer here that is not read from the volume.
- `NSURLVolumeAvailableCapacityForImportantUsageKey` and `...ForOpportunisticUsageKey` are `statfs` free space. Apple's values on APFS differ (see below),
  and the HFS+ values of Apple are not measured.
- `NSURLVolumeIsRootFileSystemKey` and `NSURLVolumeMountFromLocationKey` answer for the volume that holds the path, and `NSURLFileProtectionKey` for
  a symbolic link to a folder reads the link itself. Both differ from macOS (see the host check).

### Checked on the host

`frameworks/Backports/tests/foundation_url_resource_values_test.lua` builds `tests/Foundation/url_resource_values_test.m` twice on macOS. The oracle
calls the system's `getResourceValue:forKey:error:` and the candidate calls `revenant_resource_compute` (the library's own answer, without the system's
cache step). Both read the same fixtures: a file with an extension and one without, a file with an extended attribute, a clone of a file, a folder, an
`app` folder with an `Info.plist`, an `app` file, a `framework` folder, a sparse file, symbolic links to a file, a folder and an `app` folder, a missing
path, `/usr/lib`, `/Volumes`, `/`, `/tmp` and `/Applications/Safari.app`, for 39 keys: 741 answers.

Result: 669 answers equal macOS, and 72 differ for a known reason:

- 18 `NSURLVolumeAvailableCapacityForImportantUsageKey` and 18 `...ForOpportunisticUsageKey`: APFS counts purgeable space and withholds reserved space; an HFS+ volume has neither, and `statfs` gives the free space that both keys mean there.
- 16 `NSURLVolumeIsRootFileSystemKey` and 16 `NSURLVolumeMountFromLocationKey`: on macOS every path answers for the system volume the firmlinked data volume belongs to (`disk3s3s1`). The library answers for the volume that holds the path, which is what iOS 6 has (`/private/var` is its own volume).
- 1 `NSURLFileProtectionKey` of `/tmp`: macOS follows a symbolic link to a folder for the protection class, and the library reads the link itself (as it does for a symbolic link to a file, where macOS answers nil).
- 3 `NSURLVolumeSupportsFileProtectionKey` of `/`, `/usr/lib` and `/Applications/Safari.app`: the sealed system volume of macOS has no `MNT_CPROTECT` flag, and macOS answers `YES` for it anyway. The library answers the flag, which is the kernel's statement, and the emulated iOS 6 volume refuses the protection class without it.

The remaining answers agree on the host, including the protection class of files, the clone flag, the generation identifier, the content types of the fixtures
and the errors of a missing path (`NSCocoaErrorDomain` 260 for the new keys, as for the system's).

On the iOS 6.1.3 emulator the runtime case `foundation_url_local_keys` fails one check: the volume's `NSURLVolumeSupportsFileProtectionKey`
answers NO (the emulated data volume has no `MNT_CPROTECT`), yet `F_SETPROTECTIONCLASS` succeeds, so `setResourceValue:forKey:` answers YES.
The case expects the two to agree. The emulator's `fcntl` does not check the volume flag (iLEmu, `src/kernel/arm64_data_volume.cpp`, the
`set_protection_class` branch), and its `statfs` never sets `MNT_CPROTECT`. The port answers both from the kernel, so the fault is in the
emulator's volume flags, not in the backport; the case is not changed.

### Cost of the hook

The hook is installed at load. A call that names only old keys pays one key test per key: the length and three UTF-16 units of the key index a
table of 4096 bytes, and the set of the keys the library answers is consulted only when the table has the index. Measured on the host (macOS, arm64) with `tests/Foundation`-style fixtures, 25 rounds of 100,000
calls, the smallest round of each (the host was loaded, the figures repeat within a few nanoseconds across three runs):

| Call | System only | With the hook |
| --- | --- | --- |
| `getResourceValue:forKey:error:` with `NSURLFileSizeKey` | 67 to 71 ns | 104 to 106 ns |
| `getResourceValue:forKey:error:` with `NSURLIsDirectoryKey` | 67 to 70 ns | 104 to 105 ns |
| `resourceValuesForKeys:error:` with three old keys | 232 to 241 ns | 321 to 328 ns |

A hook without the key test costs nothing measurable, so the whole cost is the test: about 35 ns per old key, about 50% of a single call, and about
90 ns over the three-key call. This does not meet the aim that a call with old keys cost practically nothing more. The test is three
`CFStringGetCharacterAtIndex` calls and a table lookup, and it is not yet reduced.
