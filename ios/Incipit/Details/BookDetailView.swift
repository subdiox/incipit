import SwiftUI

struct BookDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var model: BookDetailModel
    @ScaledMetric(relativeTo: .body) private var coverWidth = 184
    let read: (Book) -> Void
    let browse: ((BookFacet) -> Void)?

    init(selection: BookSelection, connection: Account.Connection, read: @escaping (Book) -> Void,
         browse: ((BookFacet) -> Void)?) {
        _model = State(initialValue: BookDetailModel(selection: selection, connection: connection))
        self.read = read
        self.browse = browse
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let wide = geometry.size.width >= 540 && !type.isAccessibilitySize
                let layout = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: 24))
                                  : AnyLayout(VStackLayout(spacing: 18))
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        layout {
                            BookCover(book: model.book, images: model.connection.images)
                                .frame(width: min(coverWidth, geometry.size.width * (wide ? 0.32 : 0.46)))
                                .accessibilityHidden(true)
                            BookDetailHeader(model: model, read: read, browse: browse)
                        }
                        if let error = model.detailError {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(error).font(.footnote).foregroundStyle(.secondary)
                                Button(String(localized: "common.reload")) { Task { await model.load() } }
                            }
                        }
                        BookInformation(model: model, browse: browse)
                    }
                    .padding(.horizontal, wide ? 28 : 20)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
                .background(Theme.background)
            }
            .navigationTitle(String(localized: "book.details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Label(String(localized: "common.close"), systemImage: "xmark") }
                        .disabled(model.busy)
                        .accessibilityIdentifier("closeDetails")
                }
            }
            .task { if model.loading { await model.load() } }
        }
        .tint(Theme.link)
        .interactiveDismissDisabled(model.busy)
        .alert(String(localized: "shelves.updateFailed"), isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) {
            Button(String(localized: "common.close"), role: .cancel) {}
        } message: {
            Text(model.message ?? "")
        }
    }
}
