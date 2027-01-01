import Foundation
import CoreText
import UIKit
import Testing
@testable import NineByFour

// Through 1.2 the app shipped without background audio: the project set it
// with INFOPLIST_KEY_UIBackgroundModes, which Xcode silently drops, so iOS
// suspended StanBox on lock and every sample, stream and post went quiet.
// These read the Info.plist of the app the tests run inside, so a setting
// that doesn't make it into the build fails here instead of on a phone.
struct InfoPlistTests {
    private let info = Bundle.main.infoDictionary ?? [:]

    @Test func keepsPlayingAudioWhenThePhoneLocks() {
        let modes = info["UIBackgroundModes"] as? [String] ?? []
        #expect(modes.contains("audio"))
    }

    @Test func usesTheNavyLaunchBackgroundInsteadOfAWhiteFlash() {
        let launch = info["UILaunchScreen"] as? [String: Any] ?? [:]
        #expect(launch["UIColorName"] as? String == "LaunchBackground")
    }

    @Test func stillHasTheGeneratedKeys() {
        #expect(info["CFBundleDisplayName"] as? String == "StanBox")
        // Live rooms (Phase 2) use both; the prompts must say so.
        #expect((info["NSMicrophoneUsageDescription"] as? String)?.contains("live room") == true)
        #expect((info["NSCameraUsageDescription"] as? String)?.contains("live in a room") == true)
        #expect(info["ITSAppUsesNonExemptEncryption"] as? Bool == false)
    }

    // Every file in the NineByFour folder is copied into the app, so notes
    // kept there shipped to every phone. They live at the repo root now.
    @Test func shipsNoDeveloperNotes() {
        #expect(Bundle.main.url(forResource: "CLAUDE", withExtension: "md") == nil)
        #expect(Bundle.main.urls(forResourcesWithExtension: "md", subdirectory: nil)?.isEmpty ?? true)
    }
}

// The brand display face (Unbounded) ships in the app and loads at 800.
@Suite struct BrandFontTests {
    @Test func theBundledFontIsRegisteredAndLoads() {
        let fonts = Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String]
        #expect(fonts == ["Unbounded-VF.ttf"])
        #expect(Bundle.main.url(forResource: "Unbounded-VF", withExtension: "ttf") != nil)
        #expect(Bundle.main.url(forResource: "Unbounded-OFL", withExtension: "txt") != nil)
        #expect(BrandFont.uiFont(size: 18).familyName == "Unbounded")
    }

    @Test func itIsDrawnAtTheWebsWeight() {
        let font = BrandFont.uiFont(size: 18) as CTFont
        let variation = CTFontCopyVariation(font) as? [Int: CGFloat]
        #expect(variation?[0x7767_6874] == 800)
    }
}
