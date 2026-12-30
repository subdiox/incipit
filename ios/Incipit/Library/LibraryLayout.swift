import SwiftUI

enum LibraryLayout {
    case compact, overlay, sideBySide

    init(size: CGSize) {
        if size.width >= 740 {
            self = .sideBySide
        } else if size.width >= 620 && size.width > size.height {
            self = .overlay
        } else {
            self = .compact
        }
    }
}
