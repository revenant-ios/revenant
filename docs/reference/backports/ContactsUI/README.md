# ContactsUI on iOS 6

ContactsUIBackports provides `CNContactPickerViewController` and `CNContactViewController` over the system's
AddressBookUI screens, which iOS 6 has as `ABPeoplePickerNavigationController`, `ABPersonViewController`,
`ABNewPersonViewController` and `ABUnknownPersonViewController`. Contacts come from the Contacts backport
(`CNContact`, `CNContactProperty`, `CNLabeledValue`), so an application reads the same objects on every release.

## CNContactPickerViewController

The picker is a view controller that embeds one of two screens.

- **Single selection** (no plural delegate method, no enabling predicate): the system's
  `ABPeoplePickerNavigationController` is the child. `displayedPropertyKeys` become `displayedProperties`.
  Selecting a person calls `shouldContinueAfterSelectingPerson:`, which returns the contact at once when
  `predicateForSelectionOfContact` matches, and shows the card otherwise. With no predicate the card is shown, as Apple
  documents. A property tapped on the card goes through `predicateForSelectionOfProperty`: a match returns the property,
  no predicate returns the first property tapped, and a mismatch performs the default action.
- **List** (a plural delegate method, or `predicateForEnablingContact`): iOS 6 has no multiple selection and no disabled
  rows, so the picker shows its own list in a navigation controller. The list is a `UITableView` with the system's
  collation index, checkmarks for chosen rows, and Cancel and Done bar buttons. A disabled contact is greyed and does not
  select. A contact that the selection predicate does not match opens an `ABPersonViewController` card, pushed on the
  list's navigation stack, whose property taps follow the rules above. With `didSelectContactProperties:` the list
  offers every displayed property value of every contact in sections by contact, and a value the property predicate
  refuses is greyed.

Like Apple's picker, the picker dismisses itself after a contact or property is picked and after a cancel. Multiple
selection calls `contactPicker:didSelectContacts:` or `contactPicker:didSelectContactProperties:` on Done.

## CNContactViewController

`+viewControllerForContact:` embeds an `ABPersonViewController` for the contact's record in the address book; a contact
that is not in the book is shown from an in-memory record. `+viewControllerForUnknownContact:` embeds an
`ABUnknownPersonViewController` (no editing, actions allowed), and `+viewControllerForNewContact:` embeds an
`ABNewPersonViewController` for an in-memory record made from the contact, or a blank one for nil.

The view controller forwards its `navigationItem` to the embedded screen, so the navigation bar that holds the card is the
system's, with its Edit, Done and Cancel buttons. `allowsEditing`, `allowsActions`, `shouldShowLinkedContacts`,
`displayedPropertyKeys`, `alternateName`, `message` and `highlightPropertyWithKey:identifier:` reach the screen that
supports them. A property tapped on the card asks `shouldPerformDefaultActionForContactProperty:`; without a delegate the
default action is performed.

Completion: a new contact completes with `newPersonViewController:didCompleteWithNewPerson:` and an unknown contact with
`unknownPersonViewController:didResolveToPerson:`. iOS 6 gives an existing person's card no completion callback, so a
known contact completes with `contactViewController:didCompleteWithContact:` when the card leaves the screen (a pop or a
dismissal), with the contact as it stands then. As Apple documents, the application dismisses the view controller.

## Differences from iOS 9

- The contact store and the parent container are accepted and kept. iOS 6 has one store and no containers, so neither
  changes what the screen shows. The parent group of a new contact is applied when the group exists in the address book.
- `CNContactProperty.value` is the stored value (a string, a `CNPhoneNumber`, a `CNPostalAddress`, ...); its `identifier`
  is the labeled value's identifier, and its `label` is the stored label.
- Values in a multiple-selection list are shown as text: a postal address uses `CNPostalAddressFormatter`, and other values
  their description.

## Tests

- `ContactsUIBackports_picker_logic_test` (host, macOS): the selection and enabling decisions and the property list of a
  contact, compared with the values macOS's `CNMutableContact` and `NSPredicate` give. Run with
  `xmake test -P . 'ContactsUIBackports_picker_logic_test/*'`.
- `contacts_ui` (runtime, emulator only): presents the picker and the card controllers in a window, checks the embedded
  system screen, the translation of displayed keys and of the selected contact and property, the dismissal after a pick
  and after a cancel, the multiple-selection list, the new, unknown and known card variants, and their delegate calls.
  Every record is created in memory with `ABPersonCreate`; nothing is written to an address book. The driver runs runtime
  cases only in the emulator, whose address book is a fresh copy of the firmware, so a run never touches a device's
  contacts. Run with `REVENANT_RUNTIME_CASES=contacts_ui xmake test -P . backports_runtime/contacts_ui` in a
  `--tests=device` configuration, when no other emulator runs.

The runtime case does not tap a screen, so the gestures that trigger these calls (a row tap, a card tap, Done) are
exercised by calling the same handlers; the device check of the real gestures is still open.

Status: the case is not passing yet. On the emulator its first check (the classes resolve) passes, and so does the window
and the picker object. The process then faults at 0x311150d6 when the picker's view loads its address book. The firmware
copy the emulator boots has an empty `AddressBook` folder; opening the book runs the framework's schema check, which fails
with `Could not compile statement ... FROM ABStore`. Address book paths need an emulator whose address book the harness
seeds, and the fault at that address is the one the Social and PhotosUI runs also stop at (see those documents).
