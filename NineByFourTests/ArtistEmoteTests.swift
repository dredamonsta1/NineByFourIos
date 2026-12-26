import Foundation
import Testing
@testable import NineByFour

// Story 62b: the host's custom emotes in live rooms. Same message as the web
// room; only senders whose server-signed metadata says "emotes": true count.

private let fire = ArtistEmote(emoteId: 1, code: "fire", imageUrl: "https://img/fire.png")

struct EmoteMessageTests {
    @Test func encodesAndDecodesLikeTheWeb() throws {
        let obj = try #require(JSONSerialization.jsonObject(with: RoomMessage.emoteReaction(code: "fire").encoded()) as? [String: Any])
        #expect(obj["type"] as? String == "reaction")
        #expect((obj["payload"] as? [String: Any])?["emote"] as? String == "fire")
        #expect(RoomMessage.decode(Data(#"{"type":"reaction","payload":{"emote":"fire"}}"#.utf8)) == .emoteReaction(code: "fire"))
    }

    @Test func dropsCodesThatCantBeCodes() {
        #expect(RoomMessage.decode(Data(#"{"type":"reaction","payload":{"emote":"<img src=x>"}}"#.utf8)) == nil)
        #expect(RoomMessage.decode(Data(#"{"type":"reaction","payload":{"emote":"a"}}"#.utf8)) == nil)
    }

    @Test func readsTheEmotePerkFromTheTokenMetadata() {
        #expect(RoomParticipantMeta.parse(#"{"role":"listener","userId":7,"emotes":true}"#).emotes)
        #expect(RoomParticipantMeta.parse(#"{"role":"listener","userId":8}"#).emotes == false)
    }

    @Test func theJoinResponseNamesTheHostsArtist() throws {
        let json = #"{"token":"t","role":"listener","livekit_url":"wss://x","room":{"room_id":1,"title":"Party","host_id":5,"host_artist_id":12}}"#
        let join = try JSONDecoder().decode(RoomJoinResponse.self, from: Data(json.utf8))
        #expect(join.room.hostArtistId == 12)
        #expect(APIEndpoint.artistEmotes(artistId: 12).path == "/artists/12/emotes")
        #expect(APIEndpoint.artistEmotes(artistId: 12).requiresAuth == false)
    }
}

struct ChatEmoteTests {
    @Test func turnsKnownCodesIntoEmotes() {
        #expect(ChatEmotes.split("so :fire: rn :nope:", emotes: [fire]) == [.text("so "), .emote(fire), .text(" rn :nope:")])
        #expect(ChatEmotes.split(":FIRE:", emotes: [fire]) == [.emote(fire)])
        #expect(ChatEmotes.split("plain", emotes: []) == [.text("plain")])
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct EmoteSessionTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        @Test func floatsAnEmoteOnlyFromASenderWhoseRoomPassAllowsIt() {
            let session = LiveRoomSession()
            session.setHostEmotes([fire])

            session.received(RoomMessage.emoteReaction(code: "fire").encoded(), fromIdentity: "8", senderMayEmote: false)
            #expect(session.reactions.isEmpty)

            session.received(RoomMessage.emoteReaction(code: "fire").encoded(), fromIdentity: "7", senderMayEmote: true)
            #expect(session.reactions.first?.emote == fire)
        }

        @Test func ignoresCodesTheHostDoesntHave() {
            let session = LiveRoomSession()
            session.setHostEmotes([fire])
            session.received(RoomMessage.emoteReaction(code: "other").encoded(), fromIdentity: "7", senderMayEmote: true)
            #expect(session.reactions.isEmpty)
        }

        @Test func marksChatFromAllowedSendersSoCodesBecomeEmotes() {
            let session = LiveRoomSession()
            session.received(RoomMessage.chat(username: "fan", text: ":fire:").encoded(), fromIdentity: "7", senderMayEmote: true)
            session.received(RoomMessage.chat(username: "rando", text: ":fire:").encoded(), fromIdentity: "8", senderMayEmote: false)
            #expect(session.chat.map(\.mayEmote) == [true, false])
        }

        @Test func cantSendEmotesBeforeJoining() async {
            let session = LiveRoomSession()
            session.setHostEmotes([fire])
            #expect(await session.reactEmote("fire") == false)
        }
    }
}
