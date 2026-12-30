import SwiftUI

struct ReaderControls: View {
    let model: ReaderModel
    let layout: BookLayout
    @Binding var mode: BookLayout.Mode
    @Binding var rightBound: Bool
    @Binding var coverAlone: Bool
    @Binding var fillThreeByFour: Bool
    let close: () -> Void
    let switchBook: (Book) -> Void
    @State private var switching = false
    @State private var showingSettings = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button(action: close) {
                    Label(String(localized: "common.close"), systemImage: "xmark")
                }
                .accessibilityIdentifier("close")
                Spacer()
                Text("\(layout.pageRange(at: model.page)) / \(layout.count)")
                    .font(.headline.monospacedDigit())
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .glassEffect()
                    .accessibilityIdentifier("pageLabel")
                Spacer()
                Button {
                    showingSettings = true
                } label: {
                    Label(String(localized: "reader.settings"), systemImage: "gearshape")
                }
                .accessibilityIdentifier("settings")
                .popover(isPresented: $showingSettings) {
                    ReaderSettings(mode: $mode, rightBound: $rightBound,
                                   coverAlone: $coverAlone, fillThreeByFour: $fillThreeByFour)
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .padding(12)
            .background(LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea())
            Spacer(minLength: 0)
            if model.saveFailed {
                Button(String(localized: "reader.retryPosition"), systemImage: "icloud.slash") {
                    Task { await model.flush() }
                }
                .buttonStyle(.glass)
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 12) {
                    Filmstrip(model: model, layout: layout)
                    Button {
                        switching = true
                    } label: {
                        Label(model.client == nil ? String(localized: "reader.pages") : String(localized: "reader.openBooks"), systemImage: "square.stack")
                            .labelStyle(.iconOnly)
                            .frame(width: 50, height: 50)
                            .contentShape(.circle)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityIdentifier("switchBook")
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 22)
            .padding(.top, 24)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.55)],
                                       startPoint: .top, endPoint: .bottom))
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
        .foregroundStyle(.white)
        .transition(.opacity)
        .sheet(isPresented: $switching) {
            ReaderShelf(model: model, layout: layout, switchBook: switchBook)
        }
    }
}
