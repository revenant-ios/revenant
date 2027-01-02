# UIDropSession.localDragSession on iOS 6: the live session answers, the dead classes do not

Apple's `localDragSession` is the drag session of a drag that started in this app, and nil for a drag from another app.

## The live path

A drop made by a `UIDragInteraction` in the same app creates a `RevenantDropSession` (`frameworks/Backports/src/UIKit/UIDragInteraction.m`,
`revenant_updateDropUnder:inView:`), with the interaction's current `RevenantDragSession` as its drag session. Its
`localDragSession` returns that drag session (`frameworks/Backports/src/UIKit/UIDropSession.m`). iOS 6 has no drag between apps, so
every drop the backport delivers is local, and the answer is the drag session.

## The classes that answer nil

| Class | Where | Status |
| --- | --- | --- |
| `UIDragDropSession` | `frameworks/Backports/src/UIKit/UIDragDropSession.m` | nothing allocates it; its `localDragSession` is nil by assignment |
| `RevenantTestDropSession` | `frameworks/Backports/src/UIKit/RevenantDropSequence11.m`, `localDragSession` returns nil | only `revenant_driveDropSessionAtPoint:`, which nothing calls |

Both are dead code. They are left in place: removing them is a separate change, and neither reaches a delegate.

## Not changed

No code changed for this lead. The lead's "always nil" is true only of the two dead classes above.
