import SwiftUI

struct SampleCredits: View {
    @Environment(\.dismiss) private var dismiss
    private let language = SampleComic.current.language

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Link(destination: URL(string: "https://www.peppercarrot.com/\(language)/webcomic/ep26_Books-Are-Great.html")!) {
                        Text(verbatim: language == "ja" ? "第26話　本は最高" : "#26 · Books Are Great")
                    }
                    Link(destination: URL(string: "https://www.peppercarrot.com/\(language)/webcomic/ep01_Potion-of-Flight.html")!) {
                        Text(verbatim: language == "ja" ? "第1話　飛行薬" : "#1 · The Potion of Flight")
                    }
                } header: {
                    Text(verbatim: "© \(Book.sample.byline)")
                        .textCase(nil)
                } footer: {
                    if language == "ja" {
                        Text(verbatim: "日本語訳　guruguru\n協力　Hồ Nhựt Châu")
                    }
                }
                Section {
                    Link(destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!) {
                        Text(verbatim: "Creative Commons · CC BY 4.0")
                    }
                } footer: {
                    Text(String(localized: "sample.credits.selection"))
                }
            }
            .navigationTitle(Book.sample.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Label(String(localized: "common.close"), systemImage: "xmark") }
                        .accessibilityIdentifier("closeCredits")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
