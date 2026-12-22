import SwiftUI

extension Color {
    /// Create a Color from a "#RRGGBB" (or "RRGGBB") hex string. Falls back to
    /// gray for malformed input — never crashes.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&value), cleaned.count == 6 else {
            self = .gray
            return
        }
        let r = Double((value & 0xFF0000) >> 16) / 255
        let g = Double((value & 0x00FF00) >> 8) / 255
        let b = Double(value & 0x0000FF) / 255
        self = Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    /// A line's own color, mixed with white in dark mode until it stands out from black (about 4:1).
    /// Navy lines such as Tehran's Line 2 all but disappear there otherwise.
    init(lineHex: String) {
        let base = UIColor(Color(hex: lineHex))
        self = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? base.lightenedForDark : base })
    }

    /// White or black text for a "#RRGGBB" background: black only on light colors such as Lines 3, 4 and 6.
    static func text(onHex hex: String) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        UIColor(Color(hex: hex)).getRed(&r, green: &g, blue: &b, alpha: nil)
        return 0.299 * r + 0.587 * g + 0.114 * b > 0.55 ? .black : .white
    }
}

/// Text and icon colors for states. System orange and green are only 2.2:1 on white, so light mode uses darker shades (5:1 or better).
extension ShapeStyle where Self == Color {
    static var warning: Color { adaptive(light: "#A84B00", dark: .systemOrange) }
    static var success: Color { adaptive(light: "#1C7430", dark: .systemGreen) }

    private static func adaptive(light: String, dark: UIColor) -> Color {
        let light = UIColor(Color(hex: light))
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

private extension UIColor {
    var lightenedForDark: UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: nil)
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        while 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) < 0.16 {
            r += (1 - r) * 0.05; g += (1 - g) * 0.05; b += (1 - b) * 0.05
        }
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }
}
