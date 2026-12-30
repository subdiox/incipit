import SwiftUI

struct ShelfTargetPicker: View {
    @Bindable var model: BookDetailModel
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if let series = model.book.series {
            let targets = [ShelfTarget.book(model.book.id), .series(series.id)]
            let picker = Picker(String(localized: "addToShelf.target"), selection: $model.target) {
                ForEach(targets, id: \.self) { target in
                    Text(target.title).tag(target)
                }
            }
            .disabled(model.busy)
            .accessibilityIdentifier("shelfTarget")
            if type.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
    }
}
