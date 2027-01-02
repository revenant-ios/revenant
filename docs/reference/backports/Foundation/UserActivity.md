# NSUserActivity.eligibleForSearch on iOS 6: stored, and read by nothing

`-setEligibleForSearch:` stores the flag (`frameworks/Backports/src/Foundation/NSUserActivity.m`). Nothing reads it: no class in
`frameworks/Backports/src/CoreSpotlight` refers to `NSUserActivity`, so an activity marked eligible is not indexed. The lead's
claim is confirmed.

The SDK describes the property as "Set to YES if this user activity should be indexed by App History"
(`Foundation/NSUserActivity.h`, iOS 9 and later). App History is the system's index of what the user opened, not the app's
`CSSearchableIndex`. So the target is a choice, not a fact Apple gives: either the backport's `CSSearchableIndex` store
(the store the app fills with `indexSearchableItems:`, read by the system Spotlight manager on iOS 6), or nothing.

Not changed. The index store is written under the device's cache folder and can only be checked on a jailbroken iOS 6 device,
which this change did not use. A fix needs the mapping decided first (which item identifier and attributes an activity
becomes) and a runtime case on the emulator.
