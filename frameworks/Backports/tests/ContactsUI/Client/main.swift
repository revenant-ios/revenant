import Contacts
import ContactsUI
import SwiftUI

@available(iOS 18.0, *)
struct ContactSharingView: View {
    @State private var picking = false
    @State private var selected: [String] = []
    let query: String

    var body: some View {
        VStack {
            ContactAccessButton(
                queryString: query,
                ignoredEmails: ["noreply@example.com"],
                ignoredPhoneNumbers: nil,
                approvalCallback: { identifiers in
                    selected = identifiers
                }
            )
            .contactAccessButtonCaption(.email)
            .contactAccessButtonStyle(ContactAccessButton.Style(imageTrailingEdgePadding: 8, imageWidth: 24, imageColor: .blue))

            Button("Choose contacts") {
                picking = true
            }
            .contactAccessPicker(isPresented: $picking) { identifiers in
                selected = identifiers
            }

            Text("\(selected.count) contacts approved")
        }
    }
}

@available(iOS 18.0, *)
func identifierOf(_ contact: CNMutableContact) -> UUID {
    contact.id
}

@available(iOS 18.0, *)
func captions() -> [ContactAccessButton.Caption] {
    [.email, .phone, .defaultText]
}
