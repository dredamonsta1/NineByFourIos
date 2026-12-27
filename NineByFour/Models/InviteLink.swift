import Foundation
import Observation

/// Story 48: an invite link (onstanbox.com/i/CODE) opens the app straight to
/// signup with the code filled in. The website's
/// .well-known/apple-app-site-association tells iOS these links belong to
/// the app; without the app they open the web invite page as before.
enum InviteLink {
    static let hosts: Set<String> = ["onstanbox.com", "www.onstanbox.com"]

    /// The invite code in a link, cleaned the way the server cleans it
    /// (letters and digits, upper case, at most 16), or nil if it isn't one.
    static func code(from url: URL) -> String? {
        guard let host = url.host?.lowercased(), hosts.contains(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, parts[0] == "i" else { return nil }
        let clean = String(parts[1].uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(16))
        return clean.count >= 4 ? clean : nil
    }
}

/// Who sent the invite, as GET /invites/:code tells it.
struct InviteInfo: Decodable, Sendable, Equatable {
    let inviterUsername: String
    let artistName: String?
    let hasInvites: Bool

    enum CodingKeys: String, CodingKey {
        case inviterUsername = "inviter_username"
        case artistName = "artist_name"
        case hasInvites = "has_invites"
    }

    /// "MOJO invited you" for an artist, "@dre invited you" for a fan.
    var headline: String {
        if let artistName, !artistName.isEmpty { return "\(artistName) invited you" }
        return "@\(inviterUsername) invited you"
    }
}

/// The invite waiting to be used. Kept on the device so it survives the app
/// being closed between tapping the link and finishing signup, and cleared
/// once an account is made.
@Observable
final class PendingInvite {
    private static let key = "stanbox_pending_invite"
    private let defaults: UserDefaults

    private(set) var code: String?
    /// Set when a link arrives, so the signed-out screen opens signup.
    var showSignup = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        code = defaults.string(forKey: Self.key)
    }

    /// Handles a link the app was opened with. Returns true if it was ours.
    @discardableResult
    func handle(_ url: URL, signedIn: Bool) -> Bool {
        guard let code = InviteLink.code(from: url) else { return false }
        // Already signed in: an invite is for new people; nothing to do.
        guard !signedIn else { return true }
        self.code = code
        defaults.set(code, forKey: Self.key)
        showSignup = true
        return true
    }

    func clear() {
        code = nil
        showSignup = false
        defaults.removeObject(forKey: Self.key)
    }
}
