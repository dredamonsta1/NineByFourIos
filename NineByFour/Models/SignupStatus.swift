import Foundation

/// Story 48: is signup open to anyone right now, and how many of the open
/// spots are left? GET /auth/signup-status. Until it answers (or if it
/// fails), the app behaves as invite-only, today's rule, so nobody is told
/// signup is open when it isn't.
struct SignupStatus: Decodable, Sendable, Equatable {
    let mode: String
    let cap: Int?
    let remaining: Int?
    let inviteRequired: Bool

    enum CodingKeys: String, CodingKey {
        case mode, cap, remaining
        case inviteRequired = "invite_required"
    }

    static let inviteOnly = SignupStatus(mode: "invite", cap: nil, remaining: nil, inviteRequired: true)

    var isOpen: Bool { mode == "open" && !inviteRequired }

    /// "143 spots left"
    var spotsLeftText: String? {
        guard isOpen, let remaining else { return nil }
        return remaining == 1 ? "Last spot left" : "\(remaining) spots left"
    }

    static func load() async -> SignupStatus {
        (try? await APIClient.shared.request(endpoint: .signupStatus)) ?? .inviteOnly
    }
}

/// GET /auth/username-available
struct UsernameAvailability: Decodable, Sendable {
    let available: Bool
    let message: String?
    let suggestions: [String]
}

/// What the signup form shows under the username field.
enum UsernameCheck: Equatable, Sendable {
    case unknown
    case available
    case taken(message: String, suggestions: [String])

    init(_ result: UsernameAvailability?) {
        guard let result else { self = .unknown; return }
        self = result.available
            ? .available
            : .taken(message: result.message ?? "That username is taken.", suggestions: result.suggestions)
    }

    var isTaken: Bool { if case .taken = self { return true } else { return false } }
}
