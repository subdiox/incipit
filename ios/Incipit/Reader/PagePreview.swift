import SwiftUI

/// Pages arrive in physical order. Keep their inside edges touching at the spine.
struct PagePreview: View {
    let pages: [Int]
    var contentMode: ContentMode = .fit
    let image: (Int) -> UIImage?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pages, id: \.self) { page in
                Rectangle()
                    .fill(.white.opacity(0.12))
                    .overlay(alignment: alignment(for: page)) {
                        if let bitmap = image(page) {
                            Image(uiImage: bitmap)
                                .resizable()
                                .aspectRatio(contentMode: contentMode)
                        }
                    }
                    .clipped()
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func alignment(for page: Int) -> Alignment {
        guard pages.count == 2 else { return .center }
        return page == pages.first ? .trailing : .leading
    }
}
