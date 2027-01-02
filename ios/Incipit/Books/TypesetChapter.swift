import Foundation
import CoreText
import UIKit

struct EPUBChapter: Codable {
    struct Ruby: Codable {
        let start: Int
        let length: Int
        let reading: String
    }
    var vertical = false
    var text = ""
    var ruby: [Ruby] = []
}

/// Paginate and draw with the same metrics. Page offsets use Core Text's UTF-16
/// indices, so a supplementary character or a ruby run cannot shift later pages.
final class TypesetChapter {
    static let size = CGSize(width: 540, height: 720)
    private let path = CGPath(rect: CGRect(origin: .zero, size: size).insetBy(dx: 36, dy: 40), transform: nil)
    private let framesetter: CTFramesetter
    private let options: CFDictionary
    private let length: Int

    init(_ chapter: EPUBChapter) {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 11
        style.paragraphSpacing = 6
        let string = NSMutableAttributedString(string: chapter.text, attributes: [
            .font: CTFontCreateWithName("HiraMinProN-W3" as CFString, 23, nil),
            .paragraphStyle: style,
            .verticalGlyphForm: chapter.vertical,
            .foregroundColor: CGColor(gray: 0.1, alpha: 1)
        ])
        for ruby in chapter.ruby where ruby.start >= 0 && ruby.length > 0 && ruby.start <= string.length - ruby.length {
            let annotation = CTRubyAnnotationCreateWithAttributes(.auto, .auto, .before, ruby.reading as CFString, [
                kCTRubyAnnotationSizeFactorAttributeName: 0.5,
                kCTVerticalFormsAttributeName: chapter.vertical
            ] as CFDictionary)
            string.addAttribute(NSAttributedString.Key(kCTRubyAnnotationAttributeName as String), value: annotation,
                                range: NSRange(location: ruby.start, length: ruby.length))
        }
        length = string.length
        framesetter = CTFramesetterCreateWithAttributedString(string)
        let progression: CTFrameProgression = chapter.vertical ? .rightToLeft : .topToBottom
        options = [kCTFrameProgressionAttributeName: progression.rawValue] as CFDictionary
    }

    private func frame(_ offset: Int) -> CTFrame {
        CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, options)
    }

    func offsets() throws -> [Int] {
        var starts = [Int]()
        var offset = 0
        while offset < length {
            try Task.checkCancellation()
            let visible = CTFrameGetVisibleStringRange(frame(offset))
            guard visible.length > 0 else { throw ImportError.unsupported }
            starts.append(offset)
            offset += visible.length
        }
        return starts
    }

    func draw(from offset: Int, in context: CGContext) {
        context.textMatrix = .identity
        CTFrameDraw(frame(offset), context)
    }
}
