# Intents on iOS 6: the data model, and the Swift module

iOS 6 has no Intents framework. A Siri extension is never launched there, but a messaging application, its
Siri extension and its notification service extension build against the Intents API, and the notification service builds an
`INSendMessageIntent` and keeps an image in it. The backport carries the value objects, the responses and the resolution results
such code names, so that it links, runs and behaves as the SDK describes. Nothing here talks to Siri.

## What is implemented

| File (`frameworks/Backports/src/Intents/`) | Classes |
| --- | --- |
| `RevenantIntentsResponse.m` | `INIntentResponse` with `userActivity`, and its subclasses `INSendMessageIntentResponse` (`sentMessages`), `INSearchForMessagesIntentResponse` (`messages`), `INSetMessageAttributeIntentResponse`, `INSearchCallHistoryIntentResponse` (`callRecords`) and `INStartCallIntentResponse`, each with `code`, `initWithCode:userActivity:`, secure coding, copying and a description that names the code |
| `RevenantIntentsMessages100.m` | `INSearchForMessagesIntent` (the nine-argument designated initializer, the speakable group name form, the deprecated group name form, the conditional operators and the derived group names) and `INSetMessageAttributeIntent` |
| `RevenantIntentsCalls110.m` | `INCallRecord` (the nine-argument designated initializer, the number of calls form, the six-argument form, the deprecated `caller:` forms that store the caller as the only participant) and `INSearchCallHistoryIntent` (the five-argument designated initializer, the deprecated call type form that maps one call type to its option, and the derived `callType`) |
| `RevenantIntentsResults100.m` | `INPersonResolutionResult`, `INSendMessageRecipientResolutionResult`, `INStartCallContactResolutionResult`, `INStringResolutionResult`, `INMessageAttributeResolutionResult`, `INMessageAttributeOptionsResolutionResult`, `INCallDestinationTypeResolutionResult`, `INCallRecordTypeResolutionResult` and `INCallRecordTypeOptionsResolutionResult`, each with `success`, `disambiguation`, `confirmationRequired`, `needsValue`, `notRequired` and `unsupported` constructors, and the unsupported reasons of the recipient and contact results |

The enumerators of the response codes, `INMessageAttribute`, `INMessageAttributeOptions`, `INConditionalOperator`,
`INCallRecordType`, `INCallRecordTypeOptions` and the unsupported reasons are named in these files, so the lowering takes them as implemented.

Coding, copying, equality and hash go through `coding/RevenantCoding.m`, which walks the instance variables of the class and its
superclasses. `revenant_intents_equal` and `revenant_intents_hash` compare only the instance variables of the class that asks, so
`INIntent`'s per-instance identifier does not make two equal intents differ. Copying keeps a mutable instance variable mutable, so `setImage:forParameterNamed:` works on a copy.
`NSUserActivity` is on the by-name list of classes secure decoding accepts, as iOS 6 has no such class.

## The Swift module

The SDK's Swift overlay of Intents is not shipped for armv7, so `INSendMessageIntent.setImage(_:forParameterNamed:)` with a key
path, `INParameter(keyPath:)`, the `INCallRecord` initializers with `Double?` and `Bool?`, and `INSearchCallHistoryIntent`'s `unseen`
are missing from an armv7 build.
`src/Intents/Intents.swift` is the backport's overlay for them, built with `-import-underlying-module`: the `_INIntentSetImageKeyPath`
and `INIntentSetImageKeyPath` protocols, adopted by `INIntent`, over the refined `__setImage` and `__image`; the `INParameter`
key path initializer, which turns the key path into its KVC string; the `INCallRecord` initializers and accessors; and the
`INSearchCallHistoryIntent` initializer and `unseen`. A consumer builds the `Intents` target of the `Swift` component, puts its module folder on
`-I` and links `libIntents.a`.

## Checked

- `frameworks/Backports/tests/framework_overlay_test.lua` builds the module for armv7 iOS 6.0 against the lowered SDK, typechecks
  `frameworks/Backports/tests/Intents/overlay.swift` (the call patterns, with no availability guard), and checks that the
  same file fails without the module (`has no member 'setImage'`).
- `frameworks/Backports/tests/Intents/calls_test.m` compares `INCallRecord` with the macOS class over every initializer, secure coding,
  copying and equality. The other classes are `API_UNAVAILABLE(macos)` or use types that are, so they cannot be compared there.

## Limits

- The description strings (`code=success`, `reason=noValidHandle`) are this backport's, not Apple's.
- The mapping of one `INCallRecordType` to its option and back follows the names of the two enumerations. The default operator of a
  search intent is `INConditionalOperatorAll`, the first enumerator.
- No test in the tree compares these classes with an iOS 10 or later device.

## Generated data classes

The classes of the SDK that only hold values are generated from their declarations, so no class of them is a name in a list.
`frameworks/Backports/tools/data_classes.lua` reads the Intents header AST and generates the implementation of a class when every
member it declares is covered by a rule:

- the superclass is `NSObject`, a class the sources implement, or a class generated before it;
- the class adopts only `NSCopying`, `NSSecureCoding` (directly or through a superclass) and `NSObject`;
- each property is stored in an ivar, and a designated initializer takes parameters that are declared properties of the class
  or of an ancestor, not read only in the ancestor; a `copy` property is stored as a copy;
- a plain `init` that is unavailable, or whose superclass has no plain initializer, makes the initializer refuse, since
  `[super init]` would not compile.

A generated class also gets `isEqual:` and `hash` over its own ivars, the coding of `RevenantCoding` when it is secure, and a copy when it
is copying. Equality compares the class's own ivars only, as `INIntent`'s does, so an intent's identifier does not make two intents
differ.

A class with any other member is refused and written, with its reason, to `build/generated/backports/skeleton/data-classes-refused.txt`
(framework, class, reason). The refusals are: a class method (the result-code factories of the resolution results, which need the
hand-written base's code storage), an instance method that is not an initializer (behaviour: requests, `becomeCurrent`, the shortcut
stores), an initializer whose parameter is no property, and a superclass that is refused. A refused class keeps its proxy and its
stubs, which stop with `not implemented`.

The generated Intents file compiles for armv7 with `-Werror=incomplete-implementation`, so every declared member that is not
unavailable has an implementation. The generated classes are run on the host by `frameworks/Backports/tests/data_classes_test.lua`
(copy, archive, equality and hash of a fixture); they are not run on an iOS 6 device.

## Not implemented

`INMessage`, `INDateComponentsRange` and `INRideDriver` are written by hand in `src/Intents/RevenantIntentsValues.m`. `INMessage` has
its properties as ivars (copy, secure coding and equality over the ivar walk of `coding/RevenantCoding.m`), its designated initializer with
`referencedMessage`, `sticker` and `reaction` (iOS 18), the base initializer of `messageType:serviceName:` (iOS 13.2) that the iOS 17
attachment and link categories in `IN17_0.m` chain to, and the iOS 10 and 11 forms. The iOS 18 category file is gone: its members are ivars now.
The iOS 17 members (`attachmentFiles`, `numberOfAttachments`, `linkMetadata`) stay in `IN17_0.m` with associated-object storage,
so the class declares them `@dynamic`; `audioMessageFile` has no implementation in the backport. The runtime case
`intents_value_classes` checks `INMessage` against the iOS simulator's answers.

`INDateComponentsRange` and `INRideDriver`: their initializers, properties,
`NSCopying`, `NSSecureCoding` (the ivar walk of `coding/RevenantCoding.m`, or explicit keys for `INRideDriver`'s own two
properties), equality and hash. They were measured on the iOS 27.2 simulator: an `INRideDriver` built with a nil display name
answers the formatted phone number (`+1 (555) 010-0`) there, and this backport answers the phone number as it was given (it has no
phone number formatter), so that one value differs. Its handle is of type phone number (2), the rating and name components are nil
when not given, and the `INDateComponentsRange` answers nil for its empty start, end and rule. The deprecated `INRideDriver`
initializers (the handle forms) moved into the class with them, since the category called an initializer of `INPerson` that the
SDK does not declare. The designated `INRideDriver` initializer calls `INPerson`'s `initWithPersonHandle:...customIdentifier:`.

`INMessage` is not refused by the generator any more: a hand-written `@implementation` without a category counts as implemented.

`INRecurrenceRule`, `INMessageReaction` and `INSticker` are data classes and are generated. A search intent cannot be built with a date range.

A class counts as implemented by the data-class pass only when a source file declares its `@implementation` without a category
(`data_classes.lua`, `category_only`). The categories are read from `src/Intents`, so a system class that another folder only
extends with categories, such as `NSData`, is unchanged. The generated data classes did not change: 163 before and after; the
refusals gained the three classes above and nothing else (`frameworks/Backports/tests/data_classes_test.lua` checks that a class
with a category in scope is generated).
