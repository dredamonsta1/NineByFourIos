import Foundation
import Testing
@testable import NineByFour

// Story 48 round 2: your invite link on the profile.
struct InvitesResponseTests {
    private func decode(_ json: String) throws -> InvitesResponse {
        try JSONDecoder().decode(InvitesResponse.self, from: Data(json.utf8))
    }

    @Test func explainsWhatUnlocksInvites() throws {
        let newer = try decode(#"{"code":"7K3QM2XH","link":"https://onstanbox.com/i/7K3QM2XH","invites_left":0,"granted":null,"closed":true,"needs_artists":2}"#)
        #expect(newer.note == "Add 2 more artists to your Top 20 to get 3 invites.")
        let open = try decode(#"{"code":"X","link":"https://onstanbox.com/i/X","invites_left":0,"granted":null,"closed":false,"needs_artists":0}"#)
        #expect(open.note.hasPrefix("Signup is open right now"))
    }

    @Test func speaksToFansForAnArtistsInvites() throws {
        let artist = try decode(#"{"code":"X","link":"https://onstanbox.com/i/X","invites_left":50,"granted":"artist","closed":true,"needs_artists":0}"#)
        #expect(artist.isArtist)
        #expect(artist.note == "Share this with your fans. Each signup uses one invite.")
        #expect(APIEndpoint.myInvites.path == "/invites/me")
        #expect(APIEndpoint.myInvites.requiresAuth)
    }
}
