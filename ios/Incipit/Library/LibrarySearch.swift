import SwiftUI

struct LibrarySearch: ViewModifier {
    @Binding var text: String
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $text, prompt: String(localized: "library.search"))
                .searchToolbarBehavior(.minimize)
        } else {
            content
        }
    }
}
