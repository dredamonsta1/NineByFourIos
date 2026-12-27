import SwiftUI

/// "Invite friends" on your own profile (Story 48 round 2): your link
/// (onstanbox.com/i/CODE), how many invites you have, and what unlocks them.
/// Fans get 3; verified artists get 50 for their fans.
struct InvitesResponse: Decodable, Sendable, Equatable {
    let code: String
    let link: String
    let invitesLeft: Int
    let granted: String?
    let closed: Bool
    let needsArtists: Int

    enum CodingKeys: String, CodingKey {
        case code, link, granted, closed
        case invitesLeft = "invites_left"
        case needsArtists = "needs_artists"
    }

    var isArtist: Bool { granted == "artist" }

    var note: String {
        if !closed {
            return "Signup is open right now, so friends can join straight away. Share your link and we'll remember you brought them in."
        }
        if needsArtists > 0 {
            return "Add \(needsArtists) more \(needsArtists == 1 ? "artist" : "artists") to your Top 20 to get 3 invites."
        }
        if invitesLeft == 0 { return "You've used all your invites." }
        return isArtist ? "Share this with your fans. Each signup uses one invite." : "Each friend who joins uses one invite."
    }
}

struct InvitesSection: View {
    @State private var invites: InvitesResponse?

    var body: some View {
        Group {
            if let invites, let url = URL(string: invites.link) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(invites.isArtist ? "Invite your fans" : "Invite friends")
                            .font(.headline)
                            .foregroundStyle(Color.Theme.textPrimary)
                        if invites.closed {
                            Text("\(invites.invitesLeft) left")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.Theme.contrast)
                        }
                        Spacer()
                    }
                    Text(invites.note)
                        .font(.footnote)
                        .foregroundStyle(Color.Theme.textSecondary)
                    ShareLink(item: url, message: Text("Join me on StanBox")) {
                        Label("Share your invite link", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.Theme.contrast)
                            .foregroundStyle(Color.Theme.bgBase)
                            .clipShape(Capsule())
                    }
                    Text(invites.link)
                        .font(.caption.monospaced())
                        .foregroundStyle(Color.Theme.textSecondary)
                        .textSelection(.enabled)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.Theme.bgCard)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.Theme.borderDefault, lineWidth: 1))
            }
        }
        .task { invites = try? await APIClient.shared.request(endpoint: .myInvites) }
    }
}
