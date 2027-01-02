# UIDropSession.localDragSession on iOS 6

Apple's `localDragSession` is the drag session of a drag that started in this app, and nil for a drag from another app.

## The live path

A drop made by a `UIDragInteraction` in the same app creates a `RevenantDropSession` (`frameworks/Backports/src/UIKit/UIDragInteraction.m`,
`revenant_updateDropUnder:inView:`), with the interaction's current `RevenantDragSession` as its drag session. Its
`localDragSession` returns that drag session (`frameworks/Backports/src/UIKit/UIDropSession.m`). iOS 6 has no drag between apps, so
every drop the backport delivers is local, and the answer is the drag session.

## Removed dead code

`UIDragDropSession.m` and `RevenantDropSequence11.m` were removed. Their classes answered nil for `localDragSession` and nothing
reached them:

- `UIDragDropSession` was never allocated. `UIDragDropSession` is a protocol in the iOS SDK (`UIDragSession.h`), and the SDK has
  no class of that name, so no application can use the backport's class.
- `RevenantTestDropSession` was created only by `revenant_driveDropSessionAtPoint:`, which nothing called. The same file held
  `revenant_dropInteraction`, which only that path used.

The check: `git grep` for each name finds only the two files themselves and this reference, and the built UIKit library exported
`_OBJC_CLASS_$_RevenantTestDropSession` and `_OBJC_CLASS_$_UIDragDropSession`, which nothing references.
