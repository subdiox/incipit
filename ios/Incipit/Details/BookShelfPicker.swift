import SwiftUI

struct BookShelfPicker: View {
    let model: BookDetailModel
    @State private var creating = false
    @State private var name = ""

    var body: some View {
        List {
            if let series = model.book.series {
                Section {
                    ShelfTargetPicker(model: model)
                } footer: {
                    Text(model.target == .series(series.id) ? series.name : model.book.title)
                }
            }
            Section {
                if let favorite = model.favorite { destination(favorite) }
                ForEach(model.others) { destination($0) }
            } footer: {
                Text(String(localized: "addToShelf.hint"))
            }
            Section {
                Button {
                    name = ""
                    creating = true
                } label: {
                    Label(String(localized: "addToShelf.new"), systemImage: "plus")
                }
                .accessibilityIdentifier("createShelf")
            }
        }
        .disabled(model.busy)
        .navigationTitle(String(localized: "addToShelf.button"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.busy {
                ToolbarItem(placement: .topBarTrailing) { ProgressView() }
            }
        }
        .alert(String(localized: "shelves.newShelf"), isPresented: $creating) {
            TextField(String(localized: "shelves.name"), text: $name)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Button(String(localized: "common.cancel"), role: .cancel) {}
            Button(String(localized: "addToShelf.create")) {
                let title = name
                Task { await model.createAndAdd(title) }
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text(String(localized: "addToShelf.privateHint"))
        }
    }

    private func destination(_ shelf: IncipitClient.Shelf) -> some View {
        let active = model.contains(shelf)
        return Button {
            Task { await model.toggle(shelf) }
        } label: {
            HStack {
                Label {
                    Text(shelf.isDefault ? String(localized: "shelves.favorites") : shelf.name).foregroundStyle(.primary)
                } icon: {
                    Image(systemName: shelf.isDefault ? "heart" : shelf.isPublic ? "person.2" : "books.vertical")
                        .symbolVariant(active ? .fill : .none)
                        .foregroundStyle(shelf.isDefault && active ? .pink : Theme.link)
                }
                Spacer()
                if active {
                    Image(systemName: "checkmark").fontWeight(.semibold)
                }
            }
            .contentShape(.rect)
        }
        .accessibilityIdentifier("destination-\(shelf.id)")
        .accessibilityValue(active ? String(localized: "addToShelf.added") : String(localized: "addToShelf.notAdded"))
        .accessibilityAddTraits(active ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: active)
    }
}
