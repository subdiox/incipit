import SwiftUI

struct BookCover: View {
    let book: Book
    let images: Images
    var progress: IncipitClient.Progress?
    @State private var cover: UIImage?
    @State private var failed = false

    var body: some View {
        Rectangle()
            .fill(Theme.fill)
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                if let cover {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else if failed {
                    Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(Theme.secondary)
                } else {
                    ProgressView()
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let progress, progress.totalPages > 0 {
                    if progress.page >= progress.totalPages - 1 {
                        Image(systemName: "checkmark")
                            .font(.caption.bold()).foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Theme.purple, in: .circle).padding(7)
                    } else {
                        ProgressView(value: Double(progress.page), total: Double(progress.totalPages - 1))
                            .tint(Theme.purple).background(.black.opacity(0.3))
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.border) }
            .shadow(color: .black.opacity(0.10), radius: 7, y: 4)
            .accessibilityHidden(true)
            .task(id: book.lastModified) {
                do { cover = try await images.image(book) }
                catch { failed = !Task.isCancelled }
            }
    }
}
