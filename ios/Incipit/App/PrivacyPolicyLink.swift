import SwiftUI

struct PrivacyPolicyLink: View {
    var body: some View {
        if let url = URL(string: "https://github.com/subdiox/incipit/blob/main/ios/PRIVACY.md") {
            Link(destination: url) {
                Label(String(localized: "app.privacyPolicy"), systemImage: "hand.raised")
            }
            .accessibilityIdentifier("privacyPolicy")
        }
    }
}
