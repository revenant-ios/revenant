# The Swift module of ContactsUI on iOS 6

The ContactsUI Swift surface of iOS 26.2 for `armv7-apple-ios6.0`: `ContactAccessButton` (with `Caption` and `Style`), the
`contactAccessPicker(isPresented:completionHandler:)` modifier, the `contactAccessButtonCaption(_:)` and
`contactAccessButtonStyle(_:)` modifiers, and `CNMutableContact.id`. The module is built from `frameworks/Backports/src/ContactsUI`
with `-import-underlying-module`, as the build does, and it uses the SwiftUI package and the Contacts backport.

## The permission model this is derived from

iOS 6 has no limited contacts access: an app either has access to all contacts or to none, and the person decides once. Apple's
ContactsUI offers access to contacts the app cannot see yet; with full access there are none left to offer. The behaviour below is a
decision derived from that permission model. It is not a measured Apple behaviour: the Apple interface does not say what the views
show in each state, and the Apple documentation could not be read for this check.

## What works and what answers how

| Declaration | With full access | Access not determined | Denied or restricted |
| --- | --- | --- | --- |
| `ContactAccessButton` | shows nothing | shows a button; a tap asks for access, then calls the approval closure with the identifiers of the contacts matching the query | shows nothing |
| `contactAccessPicker(isPresented:completionHandler:)` | sets `isPresented` to false and calls the handler with an empty list | asks for access, then sets `isPresented` to false and calls the handler with an empty list | sets `isPresented` to false and calls the handler with an empty list |
| `contactAccessButtonCaption(_:)`, `contactAccessButtonStyle(_:)` | stored in the environment and applied to the button | the same | the same |
| `CNMutableContact.id` | the UUID of the contact's identifier | | |

"Matching the query" is this module's definition: a contact matches when one of its email addresses or phone numbers contains the
query, ignoring case, and the addresses and numbers in `ignoredEmails` and `ignoredPhoneNumbers` are left out. If the contacts cannot be
read, the approval list is empty and the reason is printed to stderr.

`CNMutableContact.id` reads the contact's identifier as a UUID. The Contacts backport creates every identifier as a UUID string, so the
conversion always succeeds.

## Gaps

None: the digester check against Apple's iOS 26.2 interface finds no difference. The compiler's vector typedefs do not appear,
because the module imports the SDK's ContactsUI clang module as the build does.

## Tests

- `tests/toolchain/contactsui_test.lua`, in the host suite `revenant_toolchain_light`: typechecks `frameworks/Backports/tests/ContactsUI/Client/main.swift`
  for iOS against Apple's module and against this one, and runs the digester check with the empty `api-gaps.txt`.
- The client is not run: ContactsUI's Swift surface is iOS 18 and later and unavailable on macOS, so there is no Mac run to compare.
  The armv7 build is not typechecked here: the SwiftUI package for armv7 is not part of the typecheck this check runs.
