import SwiftUI

struct ReaderSettings: View {
    @Binding var mode: BookLayout.Mode
    @Binding var rightBound: Bool
    @Binding var coverAlone: Bool
    @Binding var fillThreeByFour: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ViewThatFits(in: .vertical) {
            panel.fixedSize(horizontal: false, vertical: true)
            ScrollView { panel }
                .accessibilityIdentifier("readerSettingsScroll")
        }
        .frame(idealWidth: typeSize.isAccessibilitySize ? 420 : 336)
        .labelStyle(.titleAndIcon)
        .buttonStyle(.automatic)
        .controlSize(.regular)
        .foregroundStyle(.primary)
        .presentationBackground(.black.opacity(0.4))
        .presentationCompactAdaptation(.popover)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 16) {
            choices(String(localized: "reader.layout"), selection: $mode) {
                ForEach(BookLayout.Mode.allCases, id: \.self) { value in
                    Text(value.title).tag(value)
                }
            }
            choices(String(localized: "reader.direction"), selection: $rightBound) {
                Text(String(localized: "reader.rightToLeft")).tag(true)
                Text(String(localized: "reader.leftToRight")).tag(false)
            }

            Divider()
            VStack(spacing: typeSize.isAccessibilitySize ? 16 : 0) {
                Toggle(String(localized: "reader.coverAlone"), isOn: $coverAlone)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("coverAlone")
                Toggle(String(localized: "reader.fillThreeByFour"), isOn: $fillThreeByFour)
                    .frame(minHeight: 44)
                    .accessibilityHint(String(localized: "reader.fitHint"))
                    .accessibilityIdentifier("fillThreeByFour")
            }
            .toggleStyle(.switch)
            .tint(Theme.purple)
        }
        .padding(20)
    }

    @ViewBuilder
    private func choices<Selection: Hashable>(_ title: String, selection: Binding<Selection>,
                                              @ViewBuilder options: () -> some View) -> some View {
        let picker = Picker(title, selection: selection, content: options)
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if typeSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
    }
}
