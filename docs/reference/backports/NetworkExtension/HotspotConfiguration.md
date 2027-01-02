# NEHotspotConfigurationManager on iOS 6: the failure is the documented one

The API is iOS 11 and later (`API_AVAILABLE(ios(11.0))` in the SDK), so iOS 6 has no Apple answer to copy. The backport
(`frameworks/Backports/src/NetworkExtension/NEHotspotConfigurationManager.m`) answers what Apple documents for each call.

| Call | Backport | Apple's documentation |
| --- | --- | --- |
| `applyConfiguration:completionHandler:` | the handler gets `NEHotspotConfigurationErrorInternal` | "The NSError passed to this block will be nil if the configuration is successfully stored, non-nil otherwise." |
| `getConfiguredSSIDsWithCompletionHandler:` | nil | "It returns nil if there are no networks configured by the calling application." |
| `removeConfigurationForSSID:` and `removeConfigurationForHS20DomainName:` | nothing | the backport stores no configuration, so there is nothing to remove |

The SDK header says the application "must have the `com.apple.developer.networking.HotspotConfiguration` entitlement", and
it lists `NEHotspotConfigurationErrorSystemConfiguration` for a configuration an MDM or carrier controls. It does not say which
error an app without the entitlement, or an unsupervised device, receives. The Mac SDK marks the class unavailable, so the
code cannot be read from macOS either.

Verdict: the backport's failure is the documented failure path, and the error code `Internal` is not verified against Apple.
No code changed for this lead. The backport has no path that stores a Wi-Fi configuration, so it reports a failure rather
than a success it cannot deliver.
