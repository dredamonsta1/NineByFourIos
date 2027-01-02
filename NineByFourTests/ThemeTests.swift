import SwiftUI
import Testing
import UIKit
@testable import NineByFour

// Story 68: System / Light / Dark, and colours that follow it.
struct ThemeTests {
    @Test func aMissingOrUnknownChoiceMeansSystem() {
        #expect(ThemeChoice(stored: nil) == .system)
        #expect(ThemeChoice(stored: "purple") == .system)
        #expect(ThemeChoice(stored: "light") == .light)
    }

    @Test func systemLetsThePhoneDecide() {
        #expect(ThemeChoice.system.colorScheme == nil)
        #expect(ThemeChoice.light.colorScheme == .light)
        #expect(ThemeChoice.dark.colorScheme == .dark)
    }

    @Test func usesTheWebsStorageName() {
        #expect(ThemeChoice.storageKey == "stanbox_theme")
    }

    private func hex(_ color: Color, _ style: UIUserInterfaceStyle) -> UInt {
        let ui = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (UInt((r * 255).rounded()) << 16) | (UInt((g * 255).rounded()) << 8) | UInt((b * 255).rounded())
    }

    @Test func darkKeepsTheOriginalColours() {
        #expect(hex(Color.Theme.bgBase, .dark) == 0x0A1420)
        #expect(hex(Color.Theme.contrast, .dark) == 0xD6FF3D)
        #expect(hex(Color.Theme.textBright, .dark) == 0xFFFFFF)
    }

    @Test func lightUsesRaspberryAndDeepTeal() {
        #expect(hex(Color.Theme.bgBase, .light) == 0xF6F7F9)
        #expect(hex(Color.Theme.contrast, .light) == 0xD6246E)
        #expect(hex(Color.Theme.accent, .light) == 0x0E5E5E)
        #expect(hex(Color.Theme.textBright, .light) == 0x0A1420)
    }

    @Test func onColorStaysWhite() {
        #expect(hex(Color.Theme.onColor, .light) == 0xFFFFFF)
        #expect(hex(Color.Theme.onColor, .dark) == 0xFFFFFF)
    }
}
