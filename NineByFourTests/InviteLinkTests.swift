import Foundation
import Testing
@testable import NineByFour

@MainActor @Suite struct InviteLinkTests {
    @Test func readsTheCodeFromAnInviteLink() {
        #expect(InviteLink.code(from: URL(string: "https://onstanbox.com/i/ab12cd34")!) == "AB12CD34")
        #expect(InviteLink.code(from: URL(string: "https://www.onstanbox.com/i/AB12CD34")!) == "AB12CD34")
    }

    @Test func cleansTheCodeLikeTheServer() {
        #expect(InviteLink.code(from: URL(string: "https://onstanbox.com/i/ab-12-cd-34")!) == "AB12CD34")
        let long = InviteLink.code(from: URL(string: "https://onstanbox.com/i/ABCDEFGHIJKLMNOPQRST")!)
        #expect(long?.count == 16)
    }

    @Test func ignoresLinksThatArentInvites() {
        #expect(InviteLink.code(from: URL(string: "https://onstanbox.com/profile/12")!) == nil)
        #expect(InviteLink.code(from: URL(string: "https://evil.example/i/AB12CD34")!) == nil)
        #expect(InviteLink.code(from: URL(string: "https://onstanbox.com/i/")!) == nil)
        #expect(InviteLink.code(from: URL(string: "https://onstanbox.com/i/AB")!) == nil)
        #expect(InviteLink.code(from: URL(string: "https://onstanbox.com/i/AB12CD34/extra")!) == nil)
    }

    @Test func headlineNamesTheArtistOrTheFan() {
        #expect(InviteInfo(inviterUsername: "mojo", artistName: "MOJO", hasInvites: true).headline == "MOJO invited you")
        #expect(InviteInfo(inviterUsername: "dre", artistName: nil, hasInvites: true).headline == "@dre invited you")
    }
}

@MainActor @Suite struct PendingInviteTests {
    private func freshDefaults() -> UserDefaults {
        let name = "invite-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func aLinkWhileSignedOutOpensSignupAndIsRemembered() {
        let defaults = freshDefaults()
        let pending = PendingInvite(defaults: defaults)
        let handled = pending.handle(URL(string: "https://onstanbox.com/i/AB12CD34")!, signedIn: false)
        #expect(handled)
        #expect(pending.code == "AB12CD34")
        #expect(pending.showSignup)
        // Survives the app being closed before signup.
        #expect(PendingInvite(defaults: defaults).code == "AB12CD34")
    }

    @Test func aLinkWhileSignedInChangesNothing() {
        let pending = PendingInvite(defaults: freshDefaults())
        let handled = pending.handle(URL(string: "https://onstanbox.com/i/AB12CD34")!, signedIn: true)
        #expect(handled)
        #expect(pending.code == nil)
        #expect(!pending.showSignup)
    }

    @Test func otherLinksAreLeftAlone() {
        let pending = PendingInvite(defaults: freshDefaults())
        let handled = pending.handle(URL(string: "https://onstanbox.com/events")!, signedIn: false)
        #expect(!handled)
        #expect(!pending.showSignup)
    }

    @Test func clearingForgetsIt() {
        let defaults = freshDefaults()
        let pending = PendingInvite(defaults: defaults)
        pending.handle(URL(string: "https://onstanbox.com/i/AB12CD34")!, signedIn: false)
        pending.clear()
        #expect(pending.code == nil)
        #expect(PendingInvite(defaults: defaults).code == nil)
    }

    @Test func decodesTheLookup() throws {
        let json = #"{"inviter_username":"mojo","artist_id":3,"artist_name":"MOJO","artist_image_url":null,"has_invites":true}"#
        let info = try JSONDecoder().decode(InviteInfo.self, from: Data(json.utf8))
        #expect(info == InviteInfo(inviterUsername: "mojo", artistName: "MOJO", hasInvites: true))
    }
}
