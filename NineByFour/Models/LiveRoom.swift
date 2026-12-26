import Foundation

/// A live room from GET /api/rooms (web: src/components/Rooms). Hosted on
/// LiveKit; the backend only tracks which rooms are live and hands out
/// join tokens.
struct LiveRoom: Decodable, Identifiable, Sendable, Hashable {
    let roomId: Int
    let title: String
    let description: String?
    let hostId: Int?
    let hostUsername: String?
    let participantCount: Int?
    let status: String?
    let createdAt: String?
    /// The host's artist, when the host is a verified artist: their custom
    /// emotes are used in the room (Story 62b).
    var hostArtistId: Int?

    var id: Int { roomId }

    enum CodingKeys: String, CodingKey {
        case roomId = "room_id"
        case title, description, status
        case hostId = "host_id"
        case hostUsername = "host_username"
        case participantCount = "participant_count"
        case createdAt = "created_at"
        case hostArtistId = "host_artist_id"
    }
}

/// A verified artist's custom emote (Story 62b). GET /artists/:id/emotes.
struct ArtistEmote: Decodable, Identifiable, Sendable, Equatable, Hashable {
    let emoteId: Int
    let code: String
    let imageUrl: String

    var id: Int { emoteId }

    enum CodingKeys: String, CodingKey {
        case emoteId = "emote_id"
        case code
        case imageUrl = "image_url"
    }
}

struct ArtistEmotesResponse: Decodable, Sendable {
    let emotes: [ArtistEmote]
}

/// POST /api/rooms/:id/token. Everyone but the host joins as a listener:
/// subscribe only, plus data messages (chat, raised hands).
struct RoomJoinResponse: Decodable, Sendable {
    let token: String
    let role: String
    let livekitUrl: String
    let room: LiveRoom

    enum CodingKeys: String, CodingKey {
        case token, role, room
        case livekitUrl = "livekit_url"
    }
}

/// POST /api/rooms body. The response is the new room; the app then joins it
/// through POST /rooms/:id/token like anyone else, which recognises the host
/// and returns the LiveKit URL the create response leaves out.
struct CreateRoomBody: Encodable, Sendable {
    let title: String
    let description: String?

    /// Titles are required; both are trimmed, and an empty description is
    /// sent as nothing rather than "".
    static func make(title: String, description: String) -> CreateRoomBody? {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        let d = description.trimmingCharacters(in: .whitespacesAndNewlines)
        return CreateRoomBody(title: String(t.prefix(100)), description: d.isEmpty ? nil : String(d.prefix(300)))
    }
}
