import SwiftUI

struct TagLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity, origin: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = arrange(subviews, width: bounds.width, origin: bounds.origin)
    }

    private func arrange(_ views: Subviews, width: CGFloat, origin: CGPoint?) -> CGSize {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var height: CGFloat = 0
        var widest: CGFloat = 0
        for view in views {
            let proposal = ProposedViewSize(width: min(width, view.sizeThatFits(.unspecified).width), height: nil)
            let size = view.sizeThatFits(proposal)
            if x > 0 && x + size.width > width {
                y += height
                x = 0
                height = 0
            }
            if let origin {
                view.place(at: CGPoint(x: origin.x + x, y: origin.y + y), proposal: proposal)
            }
            height = max(height, size.height)
            widest = max(widest, x + size.width)
            x += size.width + 8
        }
        return CGSize(width: width.isFinite ? width : widest, height: y + height)
    }
}
