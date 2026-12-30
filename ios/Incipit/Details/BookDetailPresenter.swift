import SwiftUI

struct BookDetailPresenter: ViewModifier {
    let connection: Account.Connection
    let read: (Book) -> Void
    var browse: ((BookFacet) -> Void)?
    @State private var selection: BookSelection?
    @State private var pending: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .environment(\.bookSelection, $selection)
            .sensoryFeedback(.impact(weight: .light), trigger: selection?.id) { _, next in next != nil }
            .sheet(item: $selection, onDismiss: {
                let action = pending
                pending = nil
                action?()
            }) { item in
                BookDetailView(selection: item, connection: connection, read: { book in
                    pending = { read(book) }
                    selection = nil
                }, browse: browse.map { open in
                    { facet in
                        pending = { open(facet) }
                        selection = nil
                    }
                })
            }
    }
}
