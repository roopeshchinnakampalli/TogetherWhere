import SwiftUI

extension Color {
    init(_ hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// One color for light mode and one for dark mode
    init(_ light: UInt32, _ dark: UInt32) {
        self.init(uiColor: UIColor { UIColor(Color($0.userInterfaceStyle == .dark ? dark : light)) })
    }

    // Words and surfaces
    static let ink = Color(0x0D2340, 0xF5F5F7)
    static let muted = Color(0x4B5F7A, 0xA6A6AD)
    static let hint = Color(0x5F6E83, 0x9A9AA1)
    static let sheet = Color(0xFFFFFF, 0x1C1C1E)
    static let card = Color(0xFFFFFF, 0x2C2C2E)
    static let panel = Color(0xEFF5FC, 0x2C2C2E)
    static let field = Color(0xEEF3F9, 0x2C2C2E)
    /// Behind a list, and the rows on it
    static let page = Color(0xF1F5FA, 0x000000)
    static let cell = Color(0xFFFFFF, 0x1C1C1E)
    static let line = Color(0xE1E8F1, 0x38383A)
    static let track = Color(0xD3DEEC, 0x48484A)
    static let notYet = Color(0xD8E0EA, 0x3F3F42)
    static let danger = Color(0xB3261E, 0xFF6961)

    // Buttons: the main one, the quiet one, and a vote you've given
    static let go = Color(0x0B57C9, 0x2270EA)
    static let onGo = Color(0xFFFFFF, 0xFFFFFF)
    static let tint = Color(0xE1EDFD, 0x3A3A3C)
    static let onTint = Color(0x0B57C9, 0x8CC4FF)
    /// Behind the row whose page is open beside it, on an iPad
    static let picked = Color(0xCFE2FD, 0x48484C)
    static let hot = Color(0xFFE4DC, 0x4F261C)
    static let onHot = Color(0xA8280F, 0xFFB3A1)
    static let chosen = Color(0x0B57C9, 0x2270EA)

    // The trail and the map
    static let trail = Color(0xFF5A3D, 0xFF6A4A)
    static let onTrail = Color(0xFFFFFF, 0x1C1C1E)
    static let road = Color(0xFFFFFF, 0x000000)
    static let pin = Color(0x0B57C9, 0xFFFFFF)
    static let land = Color(0xFBEFD2, 0x262628)
    static let contour = Color(0xEFDDB2, 0x38383A)
    static let water = Color(0x7CCDF0, 0x0B0B0C)
    static let tree = Color(0xE0BE7F, 0x4A4A4D)
    static let trunk = Color(0xB8925A, 0x38383A)

    static let sunny = Color(0xF9BC15)
    /// Letters on a friend's color, which is the same in light and dark mode
    static let onFriend = Color(0x0D2340)

    /// One color per friend. You are always yellow.
    static let friends: [Color] = [
        Color(0xFF7F6B), Color(0x35BFA8), Color(0xB798EA), Color(0x72B9F5), Color(0x9CCB5A),
        Color(0xF08FB8), Color(0xD9A066), Color(0x7F9CF5), Color(0x5CC9D6), Color(0xE58AE0),
    ]
}

/// The map's colors, which it needs as text
struct MapColors {
    let water, shallows, land, line: String
    let ridge: UInt32

    static func of(_ scheme: ColorScheme) -> MapColors {
        scheme == .dark
            ? MapColors(water: "#0B0B0C", shallows: "#161618", land: "#262628", line: "#3F3F42", ridge: 0x4A4A4D)
            : MapColors(water: "#7CCDF0", shallows: "#A9E0F6", land: "#FBEFD2", line: "#FFFFFF", ridge: 0xE0BE7F)
    }
}
