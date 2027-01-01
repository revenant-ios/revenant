# PassKit Wallet on iOS 6

iOS 6 has Passbook on iPhone and iPod touch, with `PKPassLibrary` and `PKAddPassesViewController`; on iPad the release's
`+[PKPassLibrary isPassLibraryAvailable]` answers NO. The code is in `frameworks/Backports/src/PassKit/PKWallet.m`, and the
test is `frameworks/Backports/tests/runtime/cases/passkit_wallet.m`.

The release's own members are used as they are: `isPassLibraryAvailable`, `passes`, `containsPass:`, `replacePassWithPass:`
and `initWithPass:`. The library supplies only the members that iOS 6 lacks.

## Members

| Member | iOS 6 answer |
|---|---|
| `+[PKAddPassesViewController canAddPasses]` | `+[PKPassLibrary isPassLibraryAvailable]`: YES on an iPhone with Passbook, NO on an iPad |
| `-[PKAddPassesViewController initWithPasses:]` | no passes: nil. One pass: the release's `initWithPass:`. Several passes: the first is presented, and each one that finishes presents the next from it. The app's delegate gets `addPassesViewControllerDidFinish:` once, with the first controller, after the last pass |
| `-[PKPassLibrary addPasses:withCompletionHandler:]` | no passes: `PKPassLibraryDidAddPasses` at once. Otherwise the controller of the passes is presented from the top controller of the key window, and after it is dismissed the handler gets `PKPassLibraryDidAddPasses` when every pass is in the library and `PKPassLibraryDidCancelAddPasses` otherwise |
| `-[PKPassLibrary passesOfType:]` | the passes whose `passType` is the argument; `PKPassTypeAny` gives all of them, `PKPassTypeSecureElement` none |
| `+[PKPassLibrary requestAutomaticPassPresentationSuppressionWithResponseHandler:]` | the handler gets `PKAutomaticPassPresentationSuppressionResultNotSupported` and the token is 0, as the SDK documents for a device that does not support suppression |
| `-[PKPassLibrary passesWithReaderIdentifier:]`, `remotePaymentPasses`, `remoteSecureElementPasses` | empty |
| `-[PKPassLibrary isSecureElementPassActivationAvailable]` | NO |
| `-[PKPass isRemotePass]`, `deviceName`, `secureElementPass`, `paymentPass` | NO, nil, nil, nil: a pass on iOS 6 is a local barcode pass |

Payment passes stay unsupported, as on hardware without NFC. `openPaymentSetup` does nothing and `presentPaymentPass:`
answers NO.

`addPasses:withCompletionHandler:` never reports `PKPassLibraryShouldReviewPasses`: iOS 6 adds a pass only through the sheet
that `PKAddPassesViewController` shows, so the user always reviews it there.

## How the members are installed

The generated skeleton stubs every member the release lacks with a function that aborts, and registers the stub on the class
when the class does not answer the selector yet. A category method is added only when a lookup misses, so the stub answered
first and the category never ran: `-[PKAddPassesViewController initWithPasses:]` aborted the app on iOS 6.1.3.

`PKWallet.m` therefore installs its members itself, in its `start` entry. A member is installed when the class has no method
of that selector or only a stub, which is a method whose type encoding is empty. A member the release has is left alone, so on
iOS 7 and later the release's own members are used. `setDelegate:` and `delegate` are wrapped only where the release lacks
`initWithPasses:`, so that a chained controller keeps the app's delegate.

## Checks

- `frameworks/Backports/tests/runtime/cases/passkit_wallet.m` runs on the iOS 6.1.3 emulator (`backports_runtime/passkit_wallet`).
  It checks `canAddPasses`, the pass types of `passesOfType:`, the no-NFC answers, the suppression answer, `initWithPasses:`
  with no passes, and `addPasses:` with no passes. Its negative control must fail.
- Before the change the check for `canAddPasses` failed, and the check for `passesOfType:` aborted the app on the stub.

## What is not checked

- A real pass cannot be made on the emulator or the Mac (a pass needs a signature), so the chain of several passes and the
  sheet of `addPasses:` with passes are not run. The code path is the same as the one-pass sheet, and the delegate wrap is not
  exercised by the test.
- iPad is not run. The emulator profile is an iPhone (`iPhone4,1`), so the iPad answers come from the release alone.
- Apple's answer to `addPasses:` with passes on a device without Wallet is not measured. The macOS oracle (Catalyst) gives
  `canAddPasses` NO and `initWithPasses:` with no passes nil, and an empty `addPasses:` completes with
  `PKPassLibraryDidAddPasses`. The backport answers `PKPassLibraryDidCancelAddPasses` for passes on a device without Wallet,
  which Apple's answer has not confirmed.
- The iOS 26 authorization members (`authorizationStatusForCapability:`, `requestAuthorizationForCapability:completion:`)
  answer NotDetermined. iOS 6 has no such capability, and Apple's answer for it is not measured.
