# The vertical alignment of a `UITextField` on iOS 6

A `UITextField` made in code starts with `contentVerticalAlignment` top on iOS 6 and centered on iOS 7 and later. In a field taller
than its text the text rides at the top. The backports give the field the later start.

Telegram's search field on the country sheet (48 points high, 17-point font, no border) and its phone-number fields on the entry screen
(57 points high) are taller than their text and start at top, so the text sits above the baseline of the placeholder and of the icon beside it.

## What the backports do

`frameworks/Backports/src/UIKit/UITextField+VerticalAlignment7.m` replaces `-[UITextField initWithFrame:]` on a system older than iOS 7.
After the original initialiser, a top alignment becomes center (`RevenantTextFieldAlignment.m`); any other value stays. A field loaded
from a nib keeps what the nib says (`initWithCoder:` is not touched), and an alignment an application sets after the initialiser is its own.

The later default belongs to programs linked against the SDK of iOS 7 or later, which is how Apple keeps the look of older programs. A
program linked against an earlier SDK, the release's own applications included, keeps the default of iOS 6.

## Tests

No test in the tree covers the initialiser swap on a device.
