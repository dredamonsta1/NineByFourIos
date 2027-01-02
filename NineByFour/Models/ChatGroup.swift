import Foundation

// Group chats (nineByFourApi #216): named chats of up to 10 people you
// follow who follow you back. The creator owns the group.

enum GroupLimits {
    static let maxMembers = 10
    static let nameMax = 50
    static let contentMax = 2000
}

struct GroupMember: Codable, Identifiable, Hashable, Sendable {
    let userId: Int
    let username: String
    var profileImage: String?

    var id: Int { userId }

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case username
        case profileImage = "profile_image"
    }
}

/// A row in your list of groups.
struct ChatGroup: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    var name: String
    var ownerId: Int
    var muted: Bool
    var memberCount: Int
    var previewMembers: [GroupMember]?
    var lastMessage: String?
    var lastKind: String?
    var lastMessageAt: String?
    var lastSenderUsername: String?
    var unreadCount: Int

    enum CodingKeys: String, CodingKey {
        case id, name, muted
        case ownerId = "owner_id"
        case memberCount = "member_count"
        case previewMembers = "preview_members"
        case lastMessage = "last_message"
        case lastKind = "last_kind"
        case lastMessageAt = "last_message_at"
        case lastSenderUsername = "last_sender_username"
        case unreadCount = "unread_count"
    }

    /// "fantwo and StanBox", "fantwo, StanBox and 3 others".
    var memberLine: String {
        let names = (previewMembers ?? []).map(\.username)
        let others = memberCount - 1 - names.count
        if others > 0 { return "\(names.joined(separator: ", ")) and \(others) other\(others == 1 ? "" : "s")" }
        switch names.count {
        case 0: return "Just you"
        case 1: return names[0]
        default: return "\(names.dropLast().joined(separator: ", ")) and \(names.last!)"
        }
    }

    /// What the list shows under the name.
    var previewLine: String {
        guard let kind = lastKind else { return "No messages yet" }
        if kind == "system" { return lastMessage ?? "" }
        let text = (lastMessage?.isEmpty == false ? lastMessage : nil) ?? "shared something"
        return lastSenderUsername.map { "\($0): \(text)" } ?? text
    }
}

struct GroupsResponse: Decodable, Sendable {
    let groups: [ChatGroup]
}

/// A group's name, owner and members.
struct GroupDetail: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    var name: String
    var ownerId: Int
    var muted: Bool
    var members: [GroupMember]

    enum CodingKeys: String, CodingKey {
        case id, name, muted, members
        case ownerId = "owner_id"
    }
}

/// An album or artist someone shared in a chat.
struct ShareCard: Codable, Hashable, Sendable {
    let title: String
    var subtitle: String?
    var imageUrl: String?
    let artistId: Int

    enum CodingKeys: String, CodingKey {
        case title, subtitle
        case imageUrl = "image_url"
        case artistId = "artist_id"
    }
}

struct GroupMessage: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    var senderId: Int?
    let kind: String
    let content: String
    var share: ShareCard?
    /// An artist's own track (Story 67), on messages of kind "audio".
    var track: GroupTrack?
    let createdAt: String
    var senderUsername: String?
    var senderImage: String?

    var isSystem: Bool { kind == "system" }
    var isTrack: Bool { kind == "audio" }

    enum CodingKeys: String, CodingKey {
        case id, kind, content, share, track
        case senderId = "sender_id"
        case createdAt = "created_at"
        case senderUsername = "sender_username"
        case senderImage = "sender_image"
    }
}

struct GroupMessagesPage: Decodable, Sendable {
    let messages: [GroupMessage]
    let hasMore: Bool

    enum CodingKeys: String, CodingKey {
        case messages
        case hasMore = "has_more"
    }
}

struct GroupUnread: Decodable, Sendable {
    let count: Int
}

struct GroupReadResponse: Decodable, Sendable {
    let unreadCount: Int
    enum CodingKeys: String, CodingKey { case unreadCount = "unread_count" }
}

struct GroupLeaveResponse: Decodable, Sendable {
    let left: Bool
    let groupDeleted: Bool
    enum CodingKeys: String, CodingKey {
        case left
        case groupDeleted = "group_deleted"
    }
}

struct GroupMuteResponse: Codable, Sendable {
    let muted: Bool
}

struct CreateGroupBody: Encodable {
    let name: String
    let userIds: [Int]
    enum CodingKeys: String, CodingKey {
        case name
        case userIds = "user_ids"
    }
}

struct RenameGroupBody: Encodable { let name: String }

struct AddGroupMembersBody: Encodable {
    let userIds: [Int]
    enum CodingKeys: String, CodingKey { case userIds = "user_ids" }
}

struct SendGroupMessageBody: Encodable {
    let content: String
    /// "album" or "artist" with its id adds a card; nil sends plain text
    /// (synthesized Encodable leaves nil fields out).
    var shareType: String?
    var shareId: Int?

    enum CodingKeys: String, CodingKey {
        case content
        case shareType = "share_type"
        case shareId = "share_id"
    }
}

/// POST with no fields; encodes as {}.
struct EmptyBody: Encodable {}

// MARK: - Tracks (Story 67)

/// A verified artist's own track in a group. Private to the group: members
/// play it through a signed link from /groups/:id/messages/:messageId/stream.
struct GroupTrack: Codable, Hashable, Sendable {
    let title: String
    var durationSeconds: Int?
    let artistId: Int
    let artistName: String
    var artistImage: String?

    /// 201 -> "3:21".
    var durationText: String? {
        guard let s = durationSeconds, s > 0 else { return nil }
        return "\(s / 60):\(String(format: "%02d", s % 60))"
    }

    enum CodingKeys: String, CodingKey {
        case title
        case durationSeconds = "duration_seconds"
        case artistId = "artist_id"
        case artistName = "artist_name"
        case artistImage = "artist_image"
    }
}

nonisolated enum GroupTrackLimits {
    static let extensions = ["mp3", "m4a", "wav", "aac"]
    static let maxBytes = 50 * 1024 * 1024
    static let titleMax = 120

    /// Why this file can't be shared, or nil if it can be tried. The server
    /// checks again (and the 15-minute limit) after the upload.
    static func problem(fileName: String, bytes: Int) -> String? {
        let ext = (fileName as NSString).pathExtension.lowercased()
        if !extensions.contains(ext) { return "The track must be an MP3, M4A, WAV or AAC file." }
        if bytes > maxBytes { return "The track must be 50 MB or smaller." }
        return nil
    }

    /// "Late_Night (demo).mp3" -> "Late Night (demo)".
    static func title(fromFileName name: String) -> String {
        let base = (name as NSString).deletingPathExtension.replacingOccurrences(of: "_", with: " ")
        return String(base.trimmingCharacters(in: .whitespaces).prefix(titleMax))
    }

    static func mimeType(fileName: String) -> String {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "mp3": return "audio/mpeg"
        case "m4a": return "audio/mp4"
        case "wav": return "audio/wav"
        case "aac": return "audio/aac"
        default: return "application/octet-stream"
        }
    }
}

/// POST /groups/:id/track/signature: params for one private upload.
nonisolated struct GroupTrackSignature: Decodable, Sendable {
    let uploadUrl: String
    let apiKey: String
    let signature: String
    let timestamp: Int
    let folder: String
    let publicId: String
    let type: String
    let allowedFormats: String

    enum CodingKeys: String, CodingKey {
        case uploadUrl = "upload_url"
        case apiKey = "api_key"
        case signature, timestamp, folder, type
        case publicId = "public_id"
        case allowedFormats = "allowed_formats"
    }
}

/// Cloudinary's answer to an upload: only the id matters.
nonisolated struct CloudinaryUpload: Decodable, Sendable {
    let publicId: String
    enum CodingKeys: String, CodingKey { case publicId = "public_id" }
}

struct ShareGroupTrackBody: Encodable {
    let publicId: String
    let title: String
    enum CodingKeys: String, CodingKey {
        case publicId = "public_id"
        case title
    }
}

struct ShareGroupTrackResponse: Decodable, Sendable {
    let message: GroupMessage
    let replacedMessageId: Int?
    enum CodingKeys: String, CodingKey {
        case message
        case replacedMessageId = "replaced_message_id"
    }
}

struct RemoveGroupTrackResponse: Decodable, Sendable {
    let removedMessageId: Int
    enum CodingKeys: String, CodingKey { case removedMessageId = "removed_message_id" }
}

/// GET /groups/:id/messages/:messageId/stream
nonisolated struct GroupTrackStream: Decodable, Sendable {
    let url: String
    let expiresAt: Int?
    enum CodingKeys: String, CodingKey {
        case url
        case expiresAt = "expires_at"
    }
}
