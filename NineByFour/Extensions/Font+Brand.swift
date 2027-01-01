import SwiftUI
import UIKit

/// The brand display face, Unbounded, matching the web (index.css
/// `--font-display`) at weight 800. Used for the nav-bar wordmark. Body text
/// stays the system font, as the web keeps Inter. (Large nav titles keep the
/// system font: iOS 26's bars ignore UINavigationBar appearance fonts.)
///
/// Bundled as one variable font (Fonts/Unbounded-VF.ttf, SIL Open Font
/// License in Fonts/Unbounded-OFL.txt), listed under UIAppFonts in
/// NineByFour-Info.plist. The weight is set on the font's own weight axis:
/// a variable font's named instances can't be picked by SwiftUI's
/// `.fontWeight`, and `UIFont(name:)` alone gives the 400 default.
enum BrandFont {
    static let postScriptName = "Unbounded-Regular"
    /// The weight the web uses for the wordmark, headings and ranks.
    static let displayWeight: CGFloat = 800

    /// 'wght', the OpenType weight axis.
    private static let weightAxis = 0x7767_6874

    /// Unbounded at `size` and `weight`, or the system heavy font if the
    /// bundled file ever fails to load, so a heading never disappears.
    static func uiFont(size: CGFloat, weight: CGFloat = displayWeight) -> UIFont {
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: postScriptName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: weight],
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        guard font.familyName == "Unbounded" else {
            return .systemFont(ofSize: size, weight: .heavy)
        }
        return font
    }
}

extension Font {
    /// Unbounded, the brand display face, at weight 800 by default.
    static func brandDisplay(size: CGFloat, weight: CGFloat = BrandFont.displayWeight) -> Font {
        Font(BrandFont.uiFont(size: size, weight: weight))
    }
}
