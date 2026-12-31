# WatchConnectivity on iOS 6

WatchConnectivityBackports supplies the classes that iOS 6 lacks: `WCSession`, `WCSessionFile`, `WCSessionFileTransfer`,
`WCSessionUserInfoTransfer` and the `WCErrorDomain` constant. Source:
`frameworks/Backports/src/WatchConnectivity/WatchConnectivity9.m`.

An iOS 6 device has no watch capability: an Apple Watch needs iOS 8 or later to pair, so no watch can be paired with it
and `WCSession.isSupported` answers NO. The answers below follow the SDK headers for that device.

## Answers on a device without a watch

- `+isSupported` is NO. `+defaultSession` returns one session object for the process.
- `activationState` is `WCSessionActivationStateNotActivated`. `hasContentPending`, `isPaired`, `isWatchAppInstalled`,
  `isComplicationEnabled` and `isReachable` are NO. `remainingComplicationUserInfoTransfers` is 0. `watchDirectoryURL` is nil.
- `applicationContext` and `receivedApplicationContext` are empty dictionaries; `outstandingUserInfoTransfers` and
  `outstandingFileTransfers` are empty arrays.
- `activateSession` calls `session:activationDidCompleteWithState:error:` with `NotActivated` and an error in `WCErrorDomain`
  with code 7002 (`WCErrorCodeSessionNotSupported`), on a serial queue, when a delegate is set. Without a delegate it does nothing.
- `sendMessage:replyHandler:errorHandler:` and `sendMessageData:replyHandler:errorHandler:` call the error handler with
  code 7002 on the same queue. `updateApplicationContext:error:` returns NO with that error.

## Not verified

No macOS framework exists (the header marks WatchConnectivity unavailable on macOS), so no host test compares these
answers. Each of the following is a choice from the headers, not a measured behaviour, and a device run must confirm it:

- `+defaultSession` on a device without watch capability: the backport returns its session object (the header documents
  no nil return). A device run confirms it.
- The code of the error from the send and update methods on such a device: 7002 is the code the header names for an
  unsupported session; Apple may return another code (for example 7004, not activated, or 7007, not reachable).
- `transferUserInfo:`, `transferCurrentComplicationUserInfo:` and `transferFile:metadata:` return a transfer object that
  is not transferring, since the header declares the return non-null. The delegate then receives
  `session:didFinishUserInfoTransfer:error:` or `session:didFinishFileTransfer:error:` with the code 7002, which the header
  documents for the transfer completion callbacks, on the delegate queue. The transfer is not in the outstanding lists.
- The coding format of `WCSessionFile` and `WCSessionUserInfoTransfer` (`NSSecureCoding`): the keys are the backport's
  (`fileURL`, `metadata`, `userInfo`), not Apple's. No object of these classes can be created on this device, so no archive
  made by Apple is read.
- The delegate queue: the header says the delegate is called on a non-main serial queue; this backport uses its own.

## Only a device can check

- `isSupported` is NO on the phone, and the activation callback arrives with the error above.
- The iOS 6 runtime loads the library and the classes resolve for an app that links WatchConnectivity.

## Runtime evidence on the iOS 6.1.3 emulator

Runtime case `frameworks/Backports/tests/runtime/cases/watch_connectivity.m` passes on the emulator and its negative control
fails. `isSupported` is NO, `defaultSession` is one object, the activation state is NotActivated, a user info transfer's
delegate receives the error in WCErrorDomain with code 7002, the message error handler receives 7002, and the application
context update returns NO with 7002. No call aborts the app.
