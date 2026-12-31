# Social on iOS 6

SocialBackports provides `SLComposeServiceViewController` and `SLComposeSheetConfigurationItem`, and answers for the two
service types that iOS 6 does not offer.

## SLComposeServiceViewController

The class is the compose sheet of iOS 6's `SLComposeViewController`, built from the system's own controls: a
`UINavigationBar` with Cancel on the left and Post on the right, a `UITextView` with a placeholder, a bold character count
at the bottom right of the text, and a grouped `UITableView` of configuration items below the text. The sheet is the root
of a `UINavigationController` that the view controller embeds, so a configuration screen pushed with
`pushConfigurationViewController:` slides in on the same navigation bar, and `popConfigurationViewController` returns.

- `textView`, `contentText`, `placeholder`: the text view and its placeholder. The placeholder shows while the text is empty.
- `charactersRemaining`: the count the application owns. A nil count hides the label; a negative count shows it in red and
  makes the content invalid.
- `isContentValid` is YES unless the count is negative. `validateContent` enables Post accordingly; the text view calls it
  as the text changes.
- `configurationItems` returns nothing by default. An item shows its title, its value (or `...` while it is pending), and a
  disclosure indicator; a tap calls its `tapHandler`. `reloadConfigurationItems` reloads the table.
- `didSelectPost` and `didSelectCancel` are the override points. Their defaults dismiss the sheet. On iOS 8 and later an
  extension's default completes its request without a post; iOS 6 has no extension request, so dismissal is the same
  outcome. `cancel` calls `didSelectCancel`.
- `loadPreviewView` returns nothing by default, and `autoCompletionViewController` is kept as set.
- `presentationAnimationDidFinish` is an empty override point; the text view takes the keyboard when the sheet appears.

The initial text and attachments come from an extension context on iOS 8 and later. iOS 6 has no extension context, so an
application that builds this sheet sets its text in the text view.

## SLComposeSheetConfigurationItem

A plain model with `title`, `value`, `valuePending` and `tapHandler`. The title and value are copied when set, and the tap
handler is copied as a block.

## Service types

`SLServiceTypeTencentWeibo` and `SLServiceTypeLinkedIn` are exported with the values Apple's SDK gives them. Their
availability is answered by `+[SLComposeViewController isAvailableForServiceType:]`, which returns NO for both on every
release: iOS 6 offers neither service, and Apple answers NO for a service that a device does not offer. The other service
types are answered by the system.

The wrap is installed at start by `REVENANT_ALIAS_WRAP` and does not change the system's answer for other services.

## Tests

- `social_compose` (runtime, emulator only): presents a compose sheet in a window and checks its navigation bar, its
  text view, the Post state with a valid and a negative count, the count label, the configuration rows and their taps,
  push and pop of a configuration screen, the Post and Cancel override points, the two service answers, and the
  constants. Run with `REVENANT_RUNTIME_CASES=social_compose xmake test -P . backports_runtime/social_compose` in a
  `--tests=device` configuration, when no other emulator runs.
- No host test: macOS has no `SLComposeSheetConfigurationItem`, and its `SLComposeServiceViewController` is an
  `NSViewController`, so there is no macOS oracle for the iOS sheet.

The screen is drawn from the system controls, but its look on iOS 6 has not been compared with the iOS 6 compose sheet on a
device. That comparison is open.

Status: the case is not passing yet. On the emulator its first checks pass (the configuration item, the two constants and
the two service answers). The process then faults at 0x311150d6 while the compose sheet's view loads, the same address at
which the ContactsUI and PhotosUI cases fault in text and font code. A probe that only creates the sheet's controls
(labels, a text view, a grouped table, a bar item) and a system font did not get past its first font call on the same
emulator, while the existing `uitextview_typing_attributes` case, which creates a text view before its fonts, passes. The
cause is open and needs a look at the emulator's text path or a device.
