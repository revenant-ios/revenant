import Foundation
import SwiftUI
import Contacts

@available(iOS 18.0, *)
public extension View {
    func contactAccessPicker(isPresented: Binding<Bool>, completionHandler: @escaping ([String]) -> Void = { _ in }) -> some View {
        modifier(ContactAccessPickerModifier(isPresented: isPresented, completionHandler: completionHandler))
    }

    func contactAccessButtonCaption(_ caption: ContactAccessButton.Caption) -> some View {
        environment(\.revenantContactAccessButtonCaption, caption)
    }

    func contactAccessButtonStyle(_ style: ContactAccessButton.Style) -> some View {
        environment(\.revenantContactAccessButtonStyle, style)
    }
}

@available(iOS 18.0, *)
public struct ContactAccessButton: View, Sendable {
    public enum Caption: String, Equatable, Hashable, Sendable {
        case email
        case phone
        case defaultText
    }

    public struct Style: Sendable {
        public static let automatic = Style()

        public let imageTrailingEdgePadding: CGFloat?
        public let imageWidth: CGFloat?
        public let imageColor: Color?

        public init(imageTrailingEdgePadding: CGFloat? = nil, imageWidth: CGFloat? = nil, imageColor: Color? = nil) {
            self.imageTrailingEdgePadding = imageTrailingEdgePadding
            self.imageWidth = imageWidth
            self.imageColor = imageColor
        }
    }

    private let queryString: String
    private let ignoredEmails: Set<String>
    private let ignoredPhoneNumbers: Set<String>
    private let approvalCallback: (([String]) -> Void)?

    @MainActor @preconcurrency
    public init(queryString query: String, ignoredEmails: Set<String>? = nil, ignoredPhoneNumbers: Set<String>? = nil,
                approvalCallback: (([String]) -> Void)? = nil) {
        self.queryString = query
        self.ignoredEmails = ignoredEmails ?? []
        self.ignoredPhoneNumbers = ignoredPhoneNumbers ?? []
        self.approvalCallback = approvalCallback
    }

    @MainActor
    public var body: some View {
        ContactAccessButtonBody(
            queryString: queryString,
            ignoredEmails: ignoredEmails,
            ignoredPhoneNumbers: ignoredPhoneNumbers,
            approvalCallback: approvalCallback
        )
    }
}

@available(iOS 18.0, *)
private struct ContactAccessButtonBody: View {
    let queryString: String
    let ignoredEmails: Set<String>
    let ignoredPhoneNumbers: Set<String>
    let approvalCallback: (([String]) -> Void)?

    @Environment(\.revenantContactAccessButtonCaption) private var caption
    @Environment(\.revenantContactAccessButtonStyle) private var style

    var body: some View {
        if ContactAccess.status == .notDetermined {
            Button {
                ContactAccess.request { _ in
                    let identifiers = ContactAccess.identifiers(
                        matching: queryString,
                        ignoredEmails: ignoredEmails,
                        ignoredPhoneNumbers: ignoredPhoneNumbers
                    )
                    approvalCallback?(identifiers)
                }
            } label: {
                Text(ContactAccess.title(for: caption))
            }
            .foregroundStyle(style.imageColor ?? .accentColor)
        }
    }
}

@available(iOS 18.0, *)
private struct ContactAccessPickerModifier: ViewModifier {
    let isPresented: Binding<Bool>
    let completionHandler: ([String]) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: isPresented.wrappedValue, initial: true) { _, presented in
            guard presented else { return }
            if ContactAccess.status == .notDetermined {
                ContactAccess.request { _ in
                    finish()
                }
            } else {
                finish()
            }
        }
    }

    private func finish() {
        isPresented.wrappedValue = false
        completionHandler([])
    }
}

private enum ContactAccess {
    static var status: CNAuthorizationStatus {
        CNContactStore.authorizationStatus(for: .contacts)
    }

    static func request(_ completion: @escaping (Bool) -> Void) {
        CNContactStore().requestAccess(for: .contacts) { granted, _ in
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }

    static func title(for caption: ContactAccessButton.Caption) -> String {
        switch caption {
        case .email: return "Add Contacts from Email"
        case .phone: return "Add Contacts from Phone"
        case .defaultText: return "Add Contacts"
        }
    }

    static func identifiers(matching query: String, ignoredEmails: Set<String>, ignoredPhoneNumbers: Set<String>) -> [String] {
        var found: [String] = []
        let request = CNContactFetchRequest(keysToFetch: [
            CNContactIdentifierKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
        ])
        do {
            try CNContactStore().enumerateContacts(with: request) { contact, _ in
                let emails = contact.emailAddresses.map { $0.value as String }.filter { !ignoredEmails.contains($0) }
                let phones = contact.phoneNumbers.map { $0.value.stringValue }.filter { !ignoredPhoneNumbers.contains($0) }
                let matches = (emails + phones).contains { $0.localizedCaseInsensitiveContains(query) }
                if matches {
                    found.append(contact.identifier)
                }
            }
        } catch {
            let line = "[ContactsUI] the contacts cannot be read, so no identifier is approved: \(error.localizedDescription)\n"
            fputs(line, stderr)
            return []
        }
        return found
    }
}

@available(iOS 18.0, *)
private struct RevenantContactAccessButtonCaptionKey: EnvironmentKey {
    static let defaultValue: ContactAccessButton.Caption = .defaultText
}

@available(iOS 18.0, *)
private struct RevenantContactAccessButtonStyleKey: EnvironmentKey {
    static let defaultValue: ContactAccessButton.Style = .automatic
}

@available(iOS 18.0, *)
extension EnvironmentValues {
    var revenantContactAccessButtonCaption: ContactAccessButton.Caption {
        get { self[RevenantContactAccessButtonCaptionKey.self] }
        set { self[RevenantContactAccessButtonCaptionKey.self] = newValue }
    }

    var revenantContactAccessButtonStyle: ContactAccessButton.Style {
        get { self[RevenantContactAccessButtonStyleKey.self] }
        set { self[RevenantContactAccessButtonStyleKey.self] = newValue }
    }
}

@available(iOS 18.0, *)
extension CNMutableContact {
    public override var id: UUID {
        UUID(uuidString: identifier)!
    }
}
