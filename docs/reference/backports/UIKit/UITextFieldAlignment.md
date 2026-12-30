# The vertical alignment of a `UITextField` on iOS 6

A `UITextField` made in code starts with `contentVerticalAlignment` top on iOS 6 and centered on iOS 7 and later. In a field taller
than its text the text rides at the top. The backports give the field the later start.

A field without a border that is taller than its text (48 or 57 points high with a 17-point font) starts at top, so the text sits above the baseline of the placeholder and of the icon beside it.

## What the backports do

`frameworks/Backports/src/UIKit/UITextField+VerticalAlignment7.m` replaces `-[UITextField initWithFrame:]` on a system older than iOS 7.
After the original initialiser, a top alignment becomes center (`RevenantTextFieldAlignment.m`); any other value stays. A field loaded
from a nib keeps what the nib says (`initWithCoder:` is not touched), and an alignment an application sets after the initialiser is its own.

An application written for iOS 6 that relied on the top start in a field taller than its text sees the text centered. A field of the
standard height shows no difference.

## Tests

No test in the tree covers the initialiser swap on a device.
