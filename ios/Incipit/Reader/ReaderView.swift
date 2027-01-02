import SwiftUI

struct ReaderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("reader.mode") private var mode = BookLayout.Mode.automatic
    @AppStorage("reader.rtl") private var defaultRightBound = true
    @State private var bookDirection: Bool?
    private var rightBound: Binding<Bool> {
        Binding(get: { bookDirection ?? defaultRightBound }, set: {
            if bookDirection == nil { defaultRightBound = $0 } else { bookDirection = $0 }
        })
    }
    @AppStorage("reader.cover") private var coverAlone = true
    @AppStorage("reader.fillThreeByFour") private var fillThreeByFour = true
    @State private var model: ReaderModel
    @State private var confirmClose = false
    @State private var closing = false

    init(deviceBook: DeviceBook) {
        self.init(book: deviceBook.book, client: DeviceSource(deviceBook))
        _bookDirection = State(initialValue: deviceBook.rightBound)
    }

    init(book: Book, client: (any ReaderSource)?, initialPage: Int = 0, showsControls: Bool = false,
         restartFinished: Bool = false) {
        let model = ReaderModel(book: book, client: client, restartFinished: restartFinished)
        model.page = initialPage
        model.controls = showsControls
        _model = State(initialValue: model)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.count > 0 {
                GeometryReader { geometry in
                    let preferred = layout(for: geometry)
                    let layout = model.showingOverview && !preferred.spread ? preferred.asOverview : preferred
                    let groups = layout.prefetchGroups(at: model.page, forward: model.readingForward)
                    // Keep the settings presentation alive when UIKit rebuilds the pages.
                    ZStack {
                        CurlReader(model: model, layout: layout, page: model.page)
                            .id(layout)
                            .ignoresSafeArea(.container, edges: .top)
                        if model.controls || voiceOver {
                            ReaderControls(model: model, layout: layout, mode: $mode,
                                           rightBound: rightBound, coverAlone: $coverAlone,
                                           fillThreeByFour: $fillThreeByFour,
                                           close: close, switchBook: changeBook)
                        }
                    }
                    .onChange(of: geometry.size.width > geometry.size.height) {
                        model.showingOverview = false
                    }
                    .onChange(of: mode) { model.showingOverview = false }
                    .task(id: groups) { await model.prefetch(groups) }
                    .onChange(of: layout.savedPage(at: model.page), initial: true) { _, index in
                        model.remember(index)
                    }
                    .animation(.easeOut(duration: 0.16), value: model.controls)
                }
                .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
            } else {
                if let error = model.error {
                    ContentUnavailableView {
                        Label(String(localized: "reader.openFailed"), systemImage: "book.closed")
                    } description: {
                        Text(error)
                    } actions: {
                        Button(String(localized: "common.retry")) { Task { await model.open() } }
                    }
                } else {
                    ProgressView()
                }
                Button(String(localized: "common.close"), systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .disabled(closing)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(model.controls ? .automatic : .hidden)
        .task(id: model.book.id) { await model.open() }
        .onChange(of: phase) {
            if phase != .active { Task { await model.flush() } }
        }
        .alert(String(localized: "reader.positionFailed"), isPresented: $confirmClose) {
            Button(String(localized: "common.retry"), action: close)
            Button(String(localized: "reader.closeWithoutSaving"), role: .destructive) { dismiss() }
            Button(String(localized: "common.cancel"), role: .cancel) {}
        }
    }

    private func layout(for geometry: GeometryProxy) -> BookLayout {
        var division: CGRect?
        if #available(iOS 27.1, *) {
            division = geometry.reservedRegions(kind: .division, options: .includeInactive).first?.frame
        }
        return BookLayout(count: model.count,
                          spread: BookLayout.usesSpread(mode, size: geometry.size, division: division),
                          rightBound: rightBound.wrappedValue, coverAlone: coverAlone, fillThreeByFour: fillThreeByFour)
    }

    private func changeBook(_ book: Book) {
        closing = true
        Task {
            await model.flush()
            closing = false
            guard !model.saveFailed else { return }
            model = ReaderModel(book: book, client: model.client)
        }
    }

    private func close() {
        closing = true
        Task {
            await model.flush()
            closing = false
            if model.saveFailed { confirmClose = true }
            else { dismiss() }
        }
    }
}
