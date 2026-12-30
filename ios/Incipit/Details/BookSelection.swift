import SwiftUI

struct BookSelection: Identifiable {
    let book: Book
    let target: ShelfTarget
    var id: Int { book.id }

    init(_ book: Book, asSeries: Bool = false) {
        self.book = book
        if asSeries, let series = book.series { target = .series(series.id) }
        else { target = .book(book.id) }
    }
}

extension EnvironmentValues {
    @Entry var bookSelection: Binding<BookSelection?> = .constant(nil)
}

/// Keep a normal system button for taps, keyboard and VoiceOver activation.
/// When the hold succeeds, releasing the button must not also start the reader.
struct BookButton<Content: View>: View {
    @Environment(\.bookSelection) private var selection
    let item: BookSelection?
    let action: () -> Void
    @ViewBuilder let label: () -> Content

    var body: some View {
        Button {
            if selection.wrappedValue == nil { action() }
        } label: {
            label().contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45, maximumDistance: 12)
            .onEnded { _ in selection.wrappedValue = item }, isEnabled: item != nil)
        .accessibilityAction(named: String(localized: "book.showDetails")) { selection.wrappedValue = item }
        .accessibilityHint(String(localized: "book.detailHint"))
    }
}
