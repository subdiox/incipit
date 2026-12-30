import SwiftUI

struct TagRules: View {
    let client: IncipitClient
    @Binding var included: [Int]
    @Binding var excluded: [Int]
    @Binding var matchAny: Bool
    let title: String

    var body: some View {
        Section(title) {
            NavigationLink {
                TagPicker(client: client, title: String(localized: "collections.includeTags"), selection: $included)
            } label: {
                LabeledContent(String(localized: "collections.includeTags"), value: included.isEmpty ? String(localized: "collections.allTags") : L10n.count("library.itemCount", included.count))
            }
            if included.count > 1 {
                Picker(String(localized: "collections.matchMode"), selection: $matchAny) {
                    Text(String(localized: "collections.matchAll")).tag(false)
                    Text(String(localized: "collections.matchAny")).tag(true)
                }
            }
            NavigationLink {
                TagPicker(client: client, title: String(localized: "collections.excludeTags"), selection: $excluded)
            } label: {
                LabeledContent(String(localized: "collections.excludeTags"), value: excluded.isEmpty ? String(localized: "common.none") : L10n.count("library.itemCount", excluded.count))
            }
        }
    }
}
