# The vertical alignment of a `UITextField` on iOS 6

A `UITextField` made in code starts with `contentVerticalAlignment` top on iOS 6 and centered on iOS 7 and later. In a field taller
than its text the text rides at the top. The backports give the field the later start.

A field without a border that is taller than its text (48 or 57 points high with a 17-point font) starts at top, so the text sits above the baseline of the placeholder and of the icon beside it.

## What the backports do

`frameworks/Backports/src/UIKit/UITextField+VerticalAlignment7.m` replaces `-[UITextField initWithFrame:]` on a system older than iOS 7.
After the original initialiser, a top alignment becomes center (`RevenantTextFieldAlignment.m`); any other value stays. A field loaded
from a nib keeps what the nib says (`initWithCoder:` is not touched), and an alignment an application sets after the initialiser is its own.

UIKit's own subclasses keep the alignment of iOS 6, because they place their text themselves: the field of a `UISearchBar`
(`UISearchBarTextField`) moves its text down by the difference already, so a centered alignment moved it down twice, to the lower
edge of the field.

The later default belongs to programs linked against the SDK of iOS 7 or later, which is how Apple keeps the look of older programs. A
program linked against an earlier SDK, the release's own applications included, keeps the default of iOS 6.

## Tests

`xmake test -P . backports_runtime/uitextfield_alignment` (with `--tests=device`) measures how far the text is from the middle of a
tall field and of the field of a search bar, on iOS 6.1.3 in the emulator.
