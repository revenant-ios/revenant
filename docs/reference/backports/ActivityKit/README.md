# revenant@activitykit

The ActivityKit framework of iOS 16.1, as one Swift module a port writes `import ActivityKit` for,
built against the `revenant@swift-runtime` a port carries.

    target("my-port")
        add_requires("revenant@swift-runtime")
        add_requires("revenant@appintents")
        add_requires("revenant@activitykit")
        add_packages("swift-runtime", "appintents", "activitykit")

## What the module is

`Activity`, its `ActivityAttributes`, `ActivityContent`, `ActivityState`, `ActivityStyle`, `PushType`,
`AlertConfiguration`, `ActivityUIDismissalPolicy`, `ActivityAuthorizationError` and
`ActivityAuthorizationInfo`, with the four update streams (`activityUpdates`, `activityStateUpdates`,
`contentStateUpdates`, `contentUpdates`) and the two push-token streams the framework names.

## The seam: there is no activity daemon

A Live Activity is a registration the system's own daemon (`chronod`) owns; it mints the push token and
draws the activity on the Lock Screen and in the Dynamic Island. iOS 6.1.3 runs no such daemon, has no
Live Activity surface and grants no entitlement for one, so the module gives the framework's own answer
for a device that does not support Live Activities, and gives it by asking:
`RevenantActivitySupport.shared.areActivitiesEnabled` is `false` with no reader installed, and a caller on a
release that does run the daemon installs the system's own answer with
`install(areActivitiesEnabled:frequentPushesEnabled:)`. From that one answer everything else follows the
framework's own way: `request` throws `ActivityAuthorizationError.unsupported`, `activities` is empty,
the streams carry nothing, and `pushToken` and `pushToStartToken` are `nil` because only the daemon
mints one.

What *is* the app's own and is real: the attributes, the content state, the stale date, the relevance
score (clipped to 0...1, as the framework's own initialiser does), the alert's two texts and its
sound, the dismissal policy, and the errors' domain, codes and sentences. The availability answer is described in
[Availability](ActivityKit/Availability.md).

## The Foundation type it is written in

`AlertConfiguration`'s `title` and `body` are `Foundation.LocalizedStringResource`, which
the Foundation of `revenant@swift-runtime` carries.

## What works, and what answers how

- Works on iOS 6: the attributes and the content (`ActivityContent` with its clipped relevance score, its stale date and its
  `description`), `AlertConfiguration` (with `==`), `ActivityStyle` (with `==`), `PushType`, `ActivityUIDismissalPolicy`, `ActivityState`
  and its stale computation, and the registry's own bookkeeping. These values are the app's and are kept as given.
- Answers on iOS 6, as the framework's answer for a device without Live Activities: `ActivityAuthorizationInfo().areActivitiesEnabled`
  and `frequentPushesEnabled` are `false`; `Activity.request` throws `ActivityAuthorizationError.unsupported`; `Activity.activities` is
  empty; `activityUpdates` and the state, content and token streams carry nothing; `pushToken` and `pushToStartToken` are `nil`;
  `ActivityAuthorizationInfo.activityEnablementUpdates` yields `false` once.
- The answers are checked on the Mac by `frameworks/Backports/tests/ActivityKit/Answers/main.swift`, which prints them and is compared with its
  `Answers/expected.txt`. The same check, and the digester check against Apple's iOS 26.2 interface, run in `tests/toolchain/activitykit_test.lua`.
- The client `frameworks/Backports/tests/ActivityKit/Client/main.swift` is the code an app would write (request, update, end, the streams, the errors). The
  suite typechecks it for iOS against Apple's module and against this module. ActivityKit is not on macOS, so the client is not run.

The iterators' `next()` is non-mutating, as Apple's is: their one-shot and last-state bookkeeping lives in a small reference cell.

The error texts (`failureReason`, `recoverySuggestion`) and the numeric `errorCode`s are this module's own. Apple's texts and codes
are not in its interface, so they are not compared; no test prints them.

## Gaps

The digester check lists one difference from Apple's iOS 26.2 module: the compiler's own vector and builtin typedefs (`__Float16x4_t` and
the like), which the SDK's clang import of the Objective-C `ActivityKit` module declares in every importing module. They are listed with
that reason as the prefix group `TypeAlias __*` in `frameworks/Backports/tests/ActivityKit/api-gaps.txt`. The module does not import that clang module: on
iOS 6 there is no `ActivityKit.framework` to link, so the clang import is not carried.

## Licence

MIT, the repository's.

## Building it on its own

The Backports build does not include this package; the `Swift` component does:

    xmake f -P . -p iphoneos -a armv7 --component=Swift -y
    xmake require -P . -y revenant@activitykit

`require` builds the package and the packages its recipe declares (here `revenant@swift-runtime` and
`revenant@appintents`), so that one command is enough. The first run also builds swift-runtime and
libcxx from source when the store does not hold
them.

If an `xmake` command waits with `package(...) is being accessed by other processes, please wait!`,
another build is using the same package store, `$XMAKE_GLOBALDIR` (default
`.cache/xmake-global`). Wait for it to finish, or give this build its own store by setting
`XMAKE_GLOBALDIR` to another folder.
