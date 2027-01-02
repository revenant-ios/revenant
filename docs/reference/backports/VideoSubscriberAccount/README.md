# VideoSubscriberAccount on iOS 6

VideoSubscriberAccountBackports supplies the value classes of the framework that iOS 6 lacks:
`VSAccountMetadataRequest`, `VSAccountProviderResponse`, `VSAccountMetadata`, `VSAccountApplicationProvider` and
`VSAccountManagerResult`. Source: `frameworks/Backports/src/VideoSubscriberAccount/VideoSubscriberAccount10.m`.

The value classes keep the defaults, copies and `init` answers that the macOS framework gives. The framework is on macOS
(its headers mark the TV provider calls macOS-unavailable only for a few symbols), so
`frameworks/Backports/tests/video_subscriber_account_test.lua` builds the same program against macOS and against the backport
and compares 64 lines.

## Implemented and checked against macOS

- `VSAccountMetadataRequest`: `init` gives `supportedAuthenticationSchemes` = `[SAML]`, empty arrays for the provider
  identifiers, the attribute names and the application providers, nil for the strings and NO for the flags. The string
  and array properties are copied on set, so a later change to the caller's object does not reach the request. `copy` is a
  distinct object with the same values.
- `VSAccountProviderResponse`: `init` gives `authenticationScheme` = `SAML` and nil `status` and `body`; `copy` works.
- `VSAccountMetadata`: `init` gives nil for every property; `copy` works.
- `VSAccountApplicationProvider`: `initWithLocalizedDisplayName:identifier:` keeps the two strings. The plain `init` and
  `copy` raise `NSInvalidArgumentException` with the reason "The init initializer is not available.", as macOS does.
- `VSAccountManagerResult`: `init` and `copy` raise the same exception; `cancel` does nothing (no result exists here).
- The constants `VSErrorDomain`, `VSErrorInfoKey*`, `VSCheckAccessOptionPrompt` and the authentication schemes come from the
  generated values recorded from macOS (`tools/constant-values.txt`). `VSAccountProviderAuthenticationSchemeSAML` is defined
  by the backport with the same value, because the host test does not link the framework.

## Not built

- `VSAccountManager`, `VSUserAccountManager`, `VSSubscriptionRegistrationCenter` and the sign-in token classes
  (`VSAutoSignInToken`, `VSAutoSignInTokenUpdateContext`, `VSAutoSignInAuthorization`). They need the TV provider account
  service, which iOS 6 does not have. The library carries the framework's generated proxy for `VSAccountManager`; its
  methods are absent, so a message to one raises `NSInvalidArgumentException` naming it, as for every unbuilt class.
- `VSUserAccount`, `VSUserAccountManager`, `VSSubscription`, `VSAppleSubscription` (iOS 11 to 26). Their values come from
  the same service; no value of them can be produced on iOS 6.
- `VSOpenTVProviderSettingsURLString` is iOS 13 and marked unavailable on macOS, so no macOS value exists to compare. It has
  no recorded value: the library exports the generated stand-in for it, which is the loader's rule for a global without
  a value.

## Only a device can check

- `supportedAuthenticationSchemes` and the `init` defaults on iOS 6: the values are macOS's; the iOS framework is not measured.
- The exceptions are raised on the phone's Objective-C runtime with the same reasons.

## Runtime evidence on the iOS 6.1.3 emulator

Runtime case `frameworks/Backports/tests/runtime/cases/video_subscriber_account.m` passes on the emulator and its negative
control fails. The account query, the access check and the metadata request each complete with their error (the missing
service, and `VSErrorCodeUnsupported`), the subscription setter raises the entitlement exception, and no call aborts the app.
