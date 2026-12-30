import SwiftUI

struct LibrarySidebarItem: View {
    let section: LibrarySection
    let selected: Bool
    let select: (LibrarySection) -> Void

    var body: some View {
        Button { select(section) } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(section.title)
                        .font(.subheadline)
                        .fontWeight(selected ? .semibold : .regular)
                    if case .shelf(let shelf) = section, shelf.isPublic, let owner = shelf.ownerName {
                        Text(owner).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } icon: {
                Image(systemName: section.symbol)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(selected ? Theme.link : Theme.secondary)
            }
            .labelStyle(SidebarLabelStyle())
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected ? Theme.link : .primary)
        .listRowInsets(EdgeInsets())
        .listRowBackground(
            RoundedRectangle(cornerRadius: 9)
                .fill(Theme.purple.opacity(selected ? 0.1 : 0))
                .padding(.vertical, 4)
        )
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
