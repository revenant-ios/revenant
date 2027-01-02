# UIAccessibilityRequestGuidedAccessSession on iOS 6: the answer Apple gives

The backport (`frameworks/Backports/src/UIKit/UIAccessibilityQueries7.m`) calls the completion handler with NO and does not
change the device's state. This is the answer Apple documents for the devices iOS 6 runs on, so it is kept.

Apple's SDK (`UIKit/UIAccessibility.h`, iOS 7 and later) says the request to lock the app into Single App mode "will only
succeed if the device is Supervised, and the app's bundle identifier has been whitelisted using Mobile Device Management".
An unsupervised device, or an app that MDM has not whitelisted, therefore gets NO. Releasing the lock follows the same
rule: with no lock in place the request does not succeed.

Two differences remain and are not changed:

- The handler runs synchronously, inside the call. Apple's header does not say on which queue or when the handler runs, and
  no iOS 6 device has an MDM whitelist to test against.
- A supervised, whitelisted device would get YES from Apple. The backport has no way to learn the supervision state, so it
  answers NO on those devices too.
