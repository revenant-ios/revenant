# The CoreSpotlight classes AppIntents extends

The five members this module adds to CoreSpotlight are AppIntents' own extensions on the three classes the CoreSpotlight
backports carry: `CSSearchableIndex.indexAppEntities(_:priority:)`, `.deleteAppEntities(ofType:)`,
`.deleteAppEntities(identifiedBy:ofType:)`, `CSSearchableItem.init(appEntity:)` and `.init(appEntity:priority:)`, plus
`associateAppEntity(_:priority:)` on the item and its attribute set. The file is
`frameworks/Backports/src/AppIntents/Spotlight.swift`.

## The classes' availability

The SDK marks the three classes iOS 9 (`CS_CLASS_AVAILABLE(10_13, 9_0)`), and the CoreSpotlight backports provide them on iOS 6.
The Swift modules of the Backports are compiled with `-disable-availability-checking`
(`frameworks/Backports/src/Swift/overlays.lua`), so the extensions name the classes without a check.

## What the extensions do

`indexAppEntities` builds a `CSSearchableItem` per entity and hands them to `indexSearchableItems`, the same call any other
caller of CoreSpotlight makes, so an entity indexed here is found by the port's search as well. The entry's content type is
the entity type's name, its title and description are the entity's own display representation, and its keywords are the
entity's synonyms. The entity's identifier is written under `appEntityIdentifier`, the key the framework's search result reads.

`deleteAppEntities(ofType:)` and `deleteAppEntities(identifiedBy:ofType:)` read the plists the backports keep, for the identifiers of one content type, and hand them to `deleteSearchableItems`. With no
CoreSpotlight backports there is no index and nothing is removed.

`NSUserActivity.appEntityIdentifier` compiles against the iPhoneOS 26.2 SDK at deployment 6.0 in the `AppIntents` build,
with no port headers. `NSUserActivity.widgetConfigurationIntent(of:)` is not in the module, because its body reads
`NSUserActivity.intent`, which the 26.2 SDK does not declare (see [the services](Services.md)).
