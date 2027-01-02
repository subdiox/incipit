#if DEBUG && targetEnvironment(simulator)
import UIKit

/// Synthetic pages for simulator gesture tests. No artwork or server is required.
enum ReaderPreview {
    static let count = 11
    static let book = Book(id: -1, title: "Reader Preview", authors: nil, series: nil,
                           lastModified: nil, formats: nil)

    static func image(page: Int, thumbnail: Bool) -> UIImage {
        let size = CGSize(width: 600, height: 830)
        let format = UIGraphicsImageRendererFormat()
        format.scale = thumbnail ? 0.4 : 2
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let bounds = CGRect(origin: .zero, size: size)
            UIColor(white: 0.96, alpha: 1).setFill()
            context.fill(bounds)
            let color = UIColor(hue: CGFloat(page) / CGFloat(count), saturation: 0.55,
                                brightness: 0.7, alpha: 1)
            color.setStroke()
            context.cgContext.stroke(bounds.insetBy(dx: 32, dy: 32), width: 4)
            let label = NSAttributedString(string: String(page + 1), attributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 160, weight: .medium),
                .foregroundColor: color
            ])
            label.draw(at: CGPoint(x: bounds.midX - label.size().width / 2,
                                   y: bounds.midY - label.size().height / 2))
        }
    }
}
#endif
