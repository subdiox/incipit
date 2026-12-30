import SwiftUI

/// Matches the shared light and dark tokens in web/src/index.css.
enum Theme {
    private static func rgb(_ value: Int) -> Color {
        Color(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        let day = UIColor(rgb(light))
        let night = UIColor(rgb(dark))
        return Color(UIColor { $0.userInterfaceStyle == .dark ? night : day })
    }

    static let background = pair(0xf5f6f8, 0x0b0b0f)
    static let card = pair(0xffffff, 0x15151f)
    static let fill = pair(0xeceef2, 0x1a1a26)
    static let border = pair(0xe2e5ea, 0x23232f)
    static let input = pair(0xd6dae0, 0x2e2e3c)
    static let text = pair(0x14141b, 0xffffff)
    static let secondary = pair(0x5b6472, 0x94a3b8)
    static let link = pair(0x5b41c8, 0xaea5f7)
    static let lightPurple = rgb(0x9384f2)
    static let purple = rgb(0x7c6cf0)
    static let action = rgb(0x6a52e3)
    static let deepPurple = rgb(0x5b41c8)
}
