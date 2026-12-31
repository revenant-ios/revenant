# UIKit: UICollectionViewFlowLayoutInvalidationContext on iOS 6

`UICollectionViewFlowLayoutInvalidationContext` (`frameworks/Backports/src/UIKit/UICollectionViewFlowLayoutInvalidationContext.m`)
is the iOS 7 subclass of the invalidation context that a flow layout receives. It adds two flags, both read and written
as properties:

- `invalidateFlowLayoutDelegateMetrics`: whether the flow layout asks its delegate again for sizes, insets and spacing.
- `invalidateFlowLayoutAttributes`: whether the flow layout discards its layout attributes.

Both start YES. The SDK header describes them as "if set to NO" the flow layout does not do the work, so YES is the
default that invalidates.

## What is and is not checked

- There is no macOS oracle: UIKit does not exist on macOS, so no host program can compile against it. The class is
  checked by its armv7 build only.
- The YES default is taken from the SDK header's wording. Apple's documentation pages for the two properties were not
  readable in this round, so the default is not confirmed against the framework.
- No device run was made in this round.

## What the flags do on iOS 6

The iOS 6 flow layout does not read these flags. The class holds them, so a layout written for iOS 7 that sets or reads
them keeps its values, but the iOS 6 flow layout does not change its behaviour with them. Making them take effect would
mean the backport's flow layout consults the context before it invalidates; that is not built.
