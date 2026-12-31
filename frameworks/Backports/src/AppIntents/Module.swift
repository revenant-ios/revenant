import Foundation

enum RevenantLocalized {
    static func resource(_ text: String) -> LocalizedStringResource {
        return LocalizedStringResource(stringLiteral: text)
    }

    static func string(of resource: LocalizedStringResource) -> String {
        return String(localized: resource)
    }
}
