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

    /// "143 of 200 spots left"
    var spotsLeftText: String? {
        guard isOpen, let remaining, let cap else { return nil }
        return remaining == 1 ? "Last spot of \(cap) left" : "\(remaining) of \(cap) spots left"
    }

    static func load() async -> SignupStatus {
        (try? await APIClient.shared.request(endpoint: .signupStatus)) ?? .inviteOnly
    }
}
