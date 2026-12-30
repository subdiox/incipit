import SwiftUI

/// Keep different SF Symbol widths from shifting either the icon center or the text.
struct SidebarLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth = 22.0

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            configuration.title
        }
    }
}
