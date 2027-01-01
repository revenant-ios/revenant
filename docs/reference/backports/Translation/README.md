# Translation on iOS 6

The Translation Swift surface of iOS 26.2 for `armv7-apple-ios6.0`: `TranslationSession` with its `Request`, `Response`, `BatchResponse`
and `Configuration`, `LanguageAvailability` with its `Status`, `TranslationError`, and the `translationTask` and
`translationPresentation` modifiers. The module is built from `frameworks/Backports/src/Translation`. The modifiers need SwiftUI.

## What the port answers

iOS 6 has no translation service and the port ships no translation models, so nothing is translated. Every declaration an app can call
answers as Apple's interface answers on a device that has no translation for the language pair:

| Call | Answer |
| --- | --- |
| `LanguageAvailability.status(from:to:)` | `.unsupported` |
| `LanguageAvailability.status(for:to:)` with an empty text | throws `TranslationError.unableToIdentifyLanguage` |
| `LanguageAvailability.status(for:to:)` with a text | `.unsupported` |
| `LanguageAvailability.supportedLanguages` | empty |
| `TranslationSession.translate(_:)`, `translations(from:)`, `translate(batch:)` | throw the refusal for the request, below |
| `TranslationSession.prepareTranslation()` | throws the refusal for the session |
| `TranslationSession.canRequestDownloads`, `isReady` (iOS 26) | `false` |

The refusal names the missing piece. A session with no target language throws `unsupportedTargetLanguage`; a session with no source
language throws `unableToIdentifyLanguage`; an empty text throws `nothingToTranslate`; any other request throws
`unsupportedLanguagePairing`. `TranslationError` has the eight errors of Apple's interface. Their `errorDescription` and `failureReason`
are the texts Apple's framework gives on the Mac, which are the same on every device; the texts were read from
`frameworks/Backports/tests/Translation/Client` run on macOS.

`translationPresentation(isPresented:text:...)` cannot present anything on iOS 6. When the binding is set, the modifier writes a line to
stderr and to the system log, clears the binding and does not call the replacement action. Apple's behaviour on a device without
translation was not measured: this is the port's choice for that case.

The empty-text answer of `status(for:to:)` is the one the Mac gives for the same call. The Mac was not measured for
`translate(_:)` with an empty text, which the port answers with `nothingToTranslate`.

## Gaps

The digester check against Apple's iOS 26.2 interface finds no difference that is not explained in
`frameworks/Backports/tests/Translation/api-gaps.txt`. The file names 26 clang builtin typedefs (`__Float16x4_t` and the like,
`__NSConstantString`, `__builtin_ms_va_list`) that Apple's module imports from the C headers. They are compiler-internal names that no
Swift program refers to.

## Tests

- `tests/toolchain/translation_test.lua`, in the host suite `revenant_toolchain_light`: typechecks `frameworks/Backports/tests/Translation/Client/main.swift`
  for iOS against Apple's module and against this one (the suite checks that the client loads this one), builds the module for the Mac and
  compares the client's output with Apple's, and runs the digester check with `api-gaps.txt`. The client prints only answers that Apple's
  macOS framework also gives: the error texts, the configuration and status equality, the unknown-pair status, the empty-text cause, and the
  request and response values. It does not print `supportedLanguages` or the status of an installed pair, which differ on the Mac.
- `frameworks/Backports/tests/translation_behaviour_test.lua`: compiles `TranslationSession.swift` with `frameworks/Backports/tests/Translation/behaviour/main.swift` and checks every refusal above.
- `frameworks/Backports/tests/translation_test.lua`: compares the `translationPresentation` and `translationTask` declarations of the
  shim with the SDK and typechecks their uses for armv7. It is not run here, see below.

## Not verified

The armv7 typecheck of `Translation.swift`: the modifiers import SwiftUI, and the SwiftUI package for armv7 is empty in the store on this
machine, so `frameworks/Backports/tests/translation_test.lua` fails with `cannot find type 'View' in scope`. `TranslationSession.swift`
typechecks and emits a module for `armv7-apple-ios6.0` with the store's Swift 6.4 compiler and the armv7 runtime `revenant@swift-runtime`
(the command is the one `revenant.apple.swift` builds, with `-disable-availability-checking`).
