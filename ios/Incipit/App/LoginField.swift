import SwiftUI

struct LoginField<Content: View>: View {
    let label: String
    let focused: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.footnote.weight(.medium)).foregroundStyle(Theme.secondary)
            HStack(spacing: 0) { content }
                .font(.body)
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .frame(minHeight: 46)
                .background(Theme.card, in: .rect(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(focused ? Theme.purple : Theme.input, lineWidth: focused ? 2 : 1)
                }
        }
    }
}
