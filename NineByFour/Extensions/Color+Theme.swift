import SwiftUI

extension Color {
    init(hex: UInt, opacity: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// A colour with a dark and a light value, picked by the trait the view
    /// is drawn in, so System / Light / Dark (ThemeChoice) recolours the app.
    init(dark: UInt, light: UInt) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .light ? light : dark))
        })
    }

    /// Light mode (Story 68) uses the web's palette A: raspberry replaces
    /// chartreuse as the contrast colour and deep teal is the accent.
    enum Theme {
        // Backgrounds
        static let bgBase = Color(dark: 0x0A1420, light: 0xF6F7F9)
        static let bgSurface = Color(dark: 0x0F1A2A, light: 0xFFFFFF)
        static let bgCard = Color(dark: 0x142030, light: 0xFFFFFF)
        static let bgCardElevated = Color(dark: 0x1E3450, light: 0xFFFFFF)
        static let bgInput = Color(dark: 0x080F1A, light: 0xEEF1F5)

        // Accent
        static let accent = Color(dark: 0x0077B6, light: 0x0E5E5E)
        static let accentLight = Color(dark: 0x00B4D8, light: 0x137878)

        /// Brand contrast: electric chartreuse in dark, raspberry in light
        /// (chartreuse can't be read on white).
        ///
        /// Reserved, per the web rule: primary CTAs, rank #1, "New" chips.
        /// NOT links, selected states, tab tint or badges — spending it on
        /// navigation is what the rule deliberately avoids, because the colour
        /// only signals "act" if it is not also signalling "you are here".
        ///
        /// Text on it must be bgBase, never white: navy on chartreuse in dark,
        /// near-white on raspberry in light.
        static let contrast = Color(dark: 0xD6FF3D, light: 0xD6246E)

        // Text
        static let textBright = Color(dark: 0xFFFFFF, light: 0x0A1420)
        static let textPrimary = Color(dark: 0xE0E6ED, light: 0x14202E)
        static let textSecondary = Color(dark: 0x8899AA, light: 0x5B6B7C)

        /// White in both modes: text on a solid accent/hot fill, or on a dark
        /// strip over a photo or video. textBright turns dark in light mode.
        static let onColor = Color.white

        // Semantic
        static let hot = Color(dark: 0xFF4D4D, light: 0xD93636)
        static let success = Color(dark: 0x00E676, light: 0x0F7E45)
        static let error = Color(dark: 0xFF6B6B, light: 0xC62828)

        // Border
        static let borderDefault = Color(dark: 0x1E3450, light: 0xE2E6EC)
    }
}
