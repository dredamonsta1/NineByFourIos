import Foundation
import Testing
@testable import NineByFour

// Story 62: live reactions in rooms. iPhone and web users share LiveKit
// rooms, so the message must match the web's JSON exactly
// (9by4app src/components/Rooms/roomReactions.js).
struct RoomReactionMessageTests {
    @Test func encodesLikeTheWeb() throws {
        let obj = try #require(JSONSerialization.jsonObject(with: RoomMessage.reaction(emoji: "🔥").encoded()) as? [String: Any])
        #expect(obj["type"] as? String == "reaction")
        let payload = try #require(obj["payload"] as? [String: Any])
        #expect(payload["emoji"] as? String == "🔥")
    }

    @Test func decodesWhatTheWebSends() {
        let data = Data(#"{"type":"reaction","payload":{"emoji":"💯"}}"#.utf8)
        #expect(RoomMessage.decode(data) == .reaction(emoji: "💯"))
    }

    @Test func dropsAnythingThatIsntARoomReaction() {
        #expect(RoomMessage.decode(Data(#"{"type":"reaction","payload":{"emoji":"spam spam"}}"#.utf8)) == nil)
        #expect(RoomMessage.decode(Data(#"{"type":"reaction","payload":{"emoji":"🍆"}}"#.utf8)) == nil)
        #expect(RoomMessage.decode(Data(#"{"type":"reaction"}"#.utf8)) == nil)
    }
}

struct RoomRateLimiterTests {
    @Test func limitsEachSenderSeparatelyAndResetsAfterTheWindow() {
        var limiter = RoomRateLimiter(limit: 2, window: 1)
        let t0 = Date(timeIntervalSince1970: 0)
        let first = limiter.allow("a", at: t0)
        let second = limiter.allow("a", at: t0.addingTimeInterval(0.01))
        let third = limiter.allow("a", at: t0.addingTimeInterval(0.02))
        let other = limiter.allow("b", at: t0.addingTimeInterval(0.02))
        let later = limiter.allow("a", at: t0.addingTimeInterval(1.05))
        #expect(first && second)
        #expect(!third)
        #expect(other)
        #expect(later)
    }
}

// The session's reaction handling, without connecting to LiveKit.
extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct RoomReactionSessionTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        @Test func floatsSomeoneElsesReactionThenRemovesIt() async throws {
            let session = LiveRoomSession()
            session.received(RoomMessage.reaction(emoji: "👏").encoded(), fromIdentity: "7")
            #expect(session.reactions.map(\.emoji) == ["👏"])
            #expect(session.reactions.first?.isMine == false)

            try await Task.sleep(for: .seconds(RoomReactions.floatSeconds + 0.4))
            #expect(session.reactions.isEmpty)
        }

        @Test func dropsAFloodFromOnePerson() {
            let session = LiveRoomSession()
            for _ in 0..<20 {
                session.received(RoomMessage.reaction(emoji: "😂").encoded(), fromIdentity: "7")
            }
            #expect(session.reactions.count == RoomReactions.rateLimit)
        }

        @Test func dropsReactionsFromSomeoneYouBlock() async {
            StubURLProtocol.stub("POST", "/moderation/block/5", status: 201)
            let session = LiveRoomSession()
            await session.block(userId: 5)
            session.received(RoomMessage.reaction(emoji: "🔥").encoded(), fromIdentity: "5")
            #expect(session.reactions.isEmpty)
        }

        @Test func keepsTheScreenFromFillingUp() {
            let session = LiveRoomSession()
            for i in 0..<(RoomReactions.maxOnScreen + 10) {
                session.received(RoomMessage.reaction(emoji: "🔥").encoded(), fromIdentity: "\(i + 100)")
            }
            #expect(session.reactions.count == RoomReactions.maxOnScreen)
        }

        @Test func cantReactBeforeJoining() async {
            let session = LiveRoomSession()
            #expect(await session.react("🔥") == false)
            #expect(session.reactions.isEmpty)
        }
    }
}
