# UIKit: UICollectionViewFlowLayoutInvalidationContext on iOS 6

`UICollectionViewFlowLayoutInvalidationContext` (`frameworks/Backports/src/UIKit/UICollectionViewFlowLayoutInvalidationContext.m`)
is the iOS 7 subclass of the invalidation context that a flow layout receives. It adds two flags, both read and written
as properties:

- `invalidateFlowLayoutDelegateMetrics`: whether the flow layout asks its delegate again for sizes, insets and spacing.
- `invalidateFlowLayoutAttributes`: whether the flow layout discards its layout attributes.

Both start YES. The SDK header describes them as "if set to NO" the flow layout does not do the work, so YES is the value
that invalidates. That default is what the class uses; it is not confirmed against Apple.

## What is and is not confirmed

- The iOS 6.1.3 firmware image has no `UICollectionViewFlowLayoutInvalidationContext` (checked by export name): the class
  is absent, not private. So the image cannot settle the default. The default stays unconfirmed.
- Apple's documentation pages for the two properties returned only their titles in this round, so the default was not
  read from Apple either.
- There is no macOS oracle: UIKit does not exist on macOS. The class is checked by its armv7 build only.
- No device run was made in this round.

## What the flags do on iOS 6

The iOS 6.1.3 flow layout has no such context and reads no such flags. The class holds the flags, so a layout written for
iOS 7 that sets or reads them keeps its values, but the iOS 6 flow layout does not change its behaviour with them. Making
them take effect would mean the backport's flow layout consults the context before it invalidates; that is not built.
