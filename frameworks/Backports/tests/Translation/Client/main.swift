import Foundation
import SwiftUI
import Translation

let english = Locale.Language(identifier: "en")
let french = Locale.Language(identifier: "fr")

let errors: [TranslationError] = [
    .unsupportedSourceLanguage,
    .unsupportedTargetLanguage,
    .unsupportedLanguagePairing,
    .unableToIdentifyLanguage,
    .nothingToTranslate,
    .alreadyCancelled,
    .notInstalled,
    .internalError,
]
for error in errors {
    print("error: \(error.errorDescription ?? "-") | \(error.failureReason ?? "-")")
}

let first = TranslationSession.Configuration(source: english, target: french)
var second = TranslationSession.Configuration(source: english, target: french)
print("same configuration: \(first == second)")
second.invalidate()
print("after invalidate: \(first == second) version \(second.version)")
print("different target: \(first == TranslationSession.Configuration(source: english, target: nil))")

print("status equal: \(LanguageAvailability.Status.installed == .installed) \(LanguageAvailability.Status.supported == .unsupported)")
print("status set: \(Set([LanguageAvailability.Status.installed, .installed, .supported]).count)")

let availability = LanguageAvailability()
let unknown = await availability.status(from: Locale.Language(identifier: "zz"), to: Locale.Language(identifier: "yy"))
print("unknown pair: \(unknown)")
do {
    _ = try await availability.status(for: "", to: nil)
    print("empty text: no error")
} catch TranslationError.unableToIdentifyLanguage {
    print("empty text: unableToIdentifyLanguage")
} catch {
    print("empty text: \(error)")
}

let request = TranslationSession.Request(sourceText: "hello", clientIdentifier: "greeting")
print("request: \(request.sourceText) \(request.clientIdentifier ?? "-")")
let response = TranslationSession.Response(sourceLanguage: english, targetLanguage: french, sourceText: "hello",
                                           targetText: "bonjour", clientIdentifier: "greeting")
print("response: \(response.sourceLanguage.languageCode?.identifier ?? "-") \(response.targetText) \(response.clientIdentifier ?? "-")")

@available(iOS 18.0, macOS 15.0, *)
struct Translating: View {
    @State private var configuration: TranslationSession.Configuration? = TranslationSession.Configuration(source: english, target: french)

    var body: some View {
        Text("hello").translationTask(configuration) { session in
            do {
                let translated = try await session.translate("hello")
                print("translated: \(translated.targetText)")
            } catch {
                print("translate: \(error)")
            }
        }
    }
}

@available(iOS 17.4, macOS 14.4, *)
func presentation(_ view: some View, presented: Binding<Bool>) -> some View {
    view.translationPresentation(isPresented: presented, text: "hello")
}
