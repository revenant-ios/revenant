# StoreKit on iOS 6

The StoreKit Swift module of iOS 26.2, for `armv7-apple-ios6.0`: a program written against Apple's `StoreKit` module
compiles with it unchanged, and what iOS 6 can carry works. The module is the Swift overlay `swiftStoreKit`, built from
`frameworks/Backports/src/StoreKit`, and the package `revenant@storekit` carries it. Its declarations are checked against Apple's
iOS 26.2 interface by the digester check in `frameworks/Backports/tests/StoreKit/api-gaps.txt`.

Apple's StoreKit 2 (`Product`, `Transaction`, `AppStore`) sits on the StoreKit that iOS 6 has: `SKProductsRequest` for the products,
`SKPaymentQueue` and its observer for purchases, restores and finishing. The module calls those; it does not reimplement them.

## What the overlay is

- It is built with `-import-underlying-module`, like the SceneKit, Vision and AuthenticationServices overlays. A Swift module named
  `StoreKit` would otherwise shadow the SDK's clang module of the same name. With the flag it re-exports it, so `SKPaymentQueue`,
  `SKProductsRequest`, `SKMutablePayment` and the rest are the SDK's, and iOS 6 has all of them.
- A consumer takes `StoreKit.swiftmodule` and `libswiftStoreKit.dylib` from the package, puts the module folder on `-I` and links the dylib.
- `Transaction.finish()` finishes the `SKPaymentTransaction` the module recorded for that transaction. The observer is attached the first
  time the module needs the queue (`Transaction.updates`, a purchase or a restore), so an app that wants transactions that arrive at
  launch should read `Transaction.updates` as soon as it starts.

## What works

| Area | Works on iOS 6 |
| --- | --- |
| Products | `Product.products(for:)` through `SKProductsRequest`: invalid identifiers are left out, as Apple's call leaves them out; `id`, `displayName`, `description`, `price` (a `Decimal` from the `NSDecimalNumber`), `displayPrice` (the price formatted in the product's locale) |
| Purchase | `Product.purchase(options:)` on the main actor: `SKMutablePayment` with the quantity and the app account token (kept as the payment's `applicationUsername`, which `revenant` backports with `SKPayment+ApplicationUsername.m`); `.success`, `.userCancelled` and `.pending` are Apple's results; the `confirmIn:` overloads call the same purchase, because iOS 6 shows its own purchase alert |
| Transactions | `Transaction` with `productID`, `purchaseDate`, `originalPurchaseDate` (the original transaction's date for a restore), `purchasedQuantity`, `appBundleID`, `appAccountToken`, `finish()`; `Transaction.updates` (an observer of the queue), `Transaction.all` and `all(for:)` and `unfinished`, `latest(for:)` and `Product.latestTransaction` |
| Restore | `AppStore.sync()` restores the completed transactions through `restoreCompletedTransactions()` and throws the error the queue reports |
| Verification | `VerificationResult`, `VerificationError` and `payloadValue` with Apple's shape and messages |
| Errors | `StoreKitError` with Apple's messages for each case, `Product.PurchaseError` with Apple's messages, `SKError` codes mapped to them |
| Store | `AppStore.canMakePayments` (`SKPaymentQueue.canMakePayments()`), `AppStore.Environment`, `AppStore.Platform` |
| Subscription periods | `Product.SubscriptionPeriod` and `SubscriptionPeriod` (the statics, `unit`, `value`, `dateRange(referenceDate:)`, `formatted(_:referenceDate:)`), `Product.SubscriptionPeriod.Unit` (ordered, with its names), `DateComponents(subscriptionPeriod:)` |
| Types | `Product.ProductType`, `Transaction.Reason`, `Transaction.OwnershipType`, `Transaction.RevocationReason`, `Transaction.OfferType`, `Product.PurchaseOption` (quantity and app account token), `InvalidRequestError` |
| Manage | `AppStore.showManageSubscriptions(in:)` opens the Settings pane of iTunes & App Stores, as described under Target page |

## What answers how on iOS 6

These answers are the ones Apple gives on a device that lacks the feature, or the facts iOS 6 holds:

- `AppStore.deviceVerificationID` is `nil` and `AppStore.ageRatingCode` is `nil`: iOS 6 issues no device verification and no age rating.
- Every transaction is `.unverified`, with `VerificationError.invalidSignature`, because iOS 6 gives no signed transaction (the JWS form).
  `payloadValue` throws that error, and `unsafePayloadValue` returns the transaction. Apple's own API gives `.unverified` for a
  transaction it cannot check the same way.
- `Transaction.reason` is `.purchase` and `ownershipType` is `.purchased`: iOS 6 has no renewals and no family sharing.
- `expirationDate`, `subscriptionGroupID`, `offerType`, `offerID` and the offer strings are `nil`; `isUpgraded` is `false`: iOS 6 has
  no subscriptions and no offers.
- `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`, `AppStore.presentOfferCodeRedeemSheet(in:)` throw `StoreKitError.unsupported`:
  the iOS 6 Settings pane lists the account's subscriptions but not a group, and no offer-code sheet exists.
- `AppStore.requestReview(in:)` does nothing: iOS 6 has no review prompt, and Apple's call shows nothing when the system does not show one.
- `Transaction.all`, `unfinished` and `latest(for:)` answer from the transactions the queue still holds. iOS 6 drops a transaction once it is
  finished, so a finished purchase is not listed.
- `Product.PurchaseOption` equality compares the kind of option, as Apple's does: two quantities are one option.

## Gaps

The digester check lists every declaration of Apple's iOS 26.2 module that the module does not have, with its reason in
`frameworks/Backports/tests/StoreKit/api-gaps.txt`. They fall into four groups:

- Types and members that need the App Store's signed data (the JWS of a transaction or the app transaction, the numeric transaction
  identifiers, price, currency, storefront, environment, revocation, device verification, signature bytes), which iOS 6 does not have.
  `VerificationResult` answers `.unverified` in their place.
- Subscriptions and subscription offers (`Product.SubscriptionInfo`, `Product.SubscriptionOffer`, `Transaction.Offer`, the subscription
  typealiases and `Product.subscription`), promotional and win-back offers and the purchase options that carry them, custom purchase
  options, and Ask to Buy in the sandbox.
- Features from iOS 14 to 26 that have no iOS 6 counterpart: external purchase links, refund requests, purchase intents, App Store
  messages, merchandising sheets, advanced commerce, payment method bindings, the BackgroundAssets downloader extension, and the
  storefront.
- Formatting and back-deployment: `Product.SubscriptionPeriod.Unit.FormatStyle` and `Product.subscriptionPeriodUnitFormatStyle`
  format with StoreKit's own unit localisation; `Product.priceFormatStyle` and `Product.subscriptionPeriodFormatStyle` need
  `Decimal.FormatStyle` and `Date.ComponentsFormatStyle`, which the Foundation this module builds against does not have. The lines that
  say "now without @backDeployed" record that Apple's SDK serves the body of these declarations to older systems through an attribute,
  and this module carries the body itself.

The localised texts (`localizedDescription`, `errorDescription`, `failureReason`, `recoverySuggestion`) are the English texts that
Apple's StoreKit prints on macOS. They are not translated: the translations are in StoreKit's own resources, which iOS 6 does not carry.

## Tests

- `tests/toolchain/storekit_test.lua`, in the host suite `revenant_toolchain_light`: builds the module for the Mac from the sources,
  compiles `frameworks/Backports/tests/StoreKit/Client/main.swift` with it and with Apple's StoreKit, runs both, and fails if the output
  differs. The client prints the subscription periods and their calendar components, the unit order, the raw values and names of the
  types, the error messages, and the verification results; none of it needs a store, an account or a user. It also runs the digester check
  of the module against the iOS 26.2 SDK with `api-gaps.txt`. Removing one declaration makes it fail (the client does not compile, and the
  digester reports the declaration as unexplained).
- `frameworks/Backports/tests/storekit_test.lua`: the URL the overlay opens, and that the compiled `SKPayment+ApplicationUsername.o`
  implements the two members it adds.
- `frameworks/Backports/tests/framework_overlay_test.lua`: the overlay builds for armv7 iOS 6.0 against the lowered SDK, and a call
  of `AppStore.showManageSubscriptions(in:)` and an `SKPaymentQueue` observer typecheck with it.

The purchase path is not run on a device here: it needs an App Store account and a network connection.

## Target page

iOS 6.1.3 has no page for subscriptions that an app can open:

- The App Store app registers the schemes `itms-apps`, `itms-appss` and `itms-services`. The strings the iOS 6.1.3 shared cache holds for
  `itms-apps:` are the actions `?action=software`, `?action=updates`, `?action=newsstand` and `?action=passbook`. The cache has no
  `manageSubscriptions`, `wa/manage` or `wa/subscriptions` string.
- The web page `https://apps.apple.com/account/subscriptions` is for a browser and does not manage a subscription on iOS 6.
- Settings registers the scheme `prefs`. `uiopen "prefs:root=STORE"` opens Settings' "iTunes & App Stores" pane, which shows the
  signed-in Apple ID at the top. The Apple ID leads to the account page where subscriptions are managed.

No test in the tree covers the account page behind the Apple ID, or the call from an app that has a window scene.
