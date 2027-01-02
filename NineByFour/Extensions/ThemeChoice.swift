import SwiftUI

/// Light / dark mode (Story 68). System follows the phone's appearance;
/// Light and Dark override it. Kept in UserDefaults under the same name the
/// web uses in localStorage.
enum ThemeChoice: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "stanbox_theme"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// nil lets the phone decide.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    init(stored: String?) {
        self = stored.flatMap(ThemeChoice.init(rawValue:)) ?? .system
    }
}
