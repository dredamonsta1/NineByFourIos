import Foundation

/// One notification (nineByFourApi #214). Named AppNotification so it
/// doesn't clash with Foundation's Notification.
struct AppNotification: Decodable, Identifiable, Sendable, Equatable {
    enum Kind: String, Decodable, Sendable {
        case follow, comment, barWin = "bar_win", unknown
    }

    let id: Int
    let kind: Kind
    let createdAt: String
    var readAt: String?
    let actorId: Int?
    let actorUsername: String?
    let actorImage: String?
    let postType: String?
    let postId: Int?
    let commentPreview: String?
    let promptId: Int?
    let promptTitle: String?

    enum CodingKeys: String, CodingKey {
        case id, kind
        case createdAt = "created_at"
        case readAt = "read_at"
        case actorId = "actor_id"
        case actorUsername = "actor_username"
        case actorImage = "actor_image"
        case postType = "post_type"
        case postId = "post_id"
        case commentPreview = "comment_preview"
        case promptId = "prompt_id"
        case promptTitle = "prompt_title"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        // A kind added to the API later shouldn't break the whole list.
        kind = Kind(rawValue: (try? c.decode(String.self, forKey: .kind)) ?? "") ?? .unknown
        createdAt = try c.decode(String.self, forKey: .createdAt)
        readAt = try c.decodeIfPresent(String.self, forKey: .readAt)
        actorId = try c.decodeIfPresent(Int.self, forKey: .actorId)
        actorUsername = try c.decodeIfPresent(String.self, forKey: .actorUsername)
        actorImage = try c.decodeIfPresent(String.self, forKey: .actorImage)
        postType = try c.decodeIfPresent(String.self, forKey: .postType)
        postId = try c.decodeIfPresent(Int.self, forKey: .postId)
        commentPreview = try c.decodeIfPresent(String.self, forKey: .commentPreview)
        promptId = try c.decodeIfPresent(Int.self, forKey: .promptId)
        promptTitle = try c.decodeIfPresent(String.self, forKey: .promptTitle)
    }

    var isUnread: Bool { readAt == nil }

    /// The line shown, and an optional quote under it.
    var text: String {
        let who = actorUsername.map { "@\($0)" } ?? "Someone"
        switch kind {
        case .follow: return "\(who) followed you"
        case .comment: return "\(who) commented on your post"
        case .barWin: return "Your breakdown won Bar of the week"
        case .unknown: return "New activity"
        }
    }

    var quote: String? {
        switch kind {
        case .comment: return commentPreview
        case .barWin: return promptTitle
        default: return nil
        }
    }

    /// Where tapping it goes.
    enum Destination: Equatable {
        case profile(userId: Int)
        case myProfile
        case prompt(id: Int)
        case none
    }

    var destination: Destination {
        switch kind {
        case .follow: return actorId.map { .profile(userId: $0) } ?? .none
        // There's no single-post screen yet; your posts are on your profile.
        case .comment: return .myProfile
        case .barWin: return promptId.map { .prompt(id: $0) } ?? .none
        case .unknown: return .none
        }
    }

    /// "now", "5m", "3h", "2d", then "Nov 1".
    static func shortAgo(_ iso: String, now: Date = Date()) -> String {
        guard let date = FeedActivities.parseDate(iso) else { return "" }
        let mins = Int(now.timeIntervalSince(date) / 60)
        if mins < 1 { return "now" }
        if mins < 60 { return "\(mins)m" }
        if mins < 24 * 60 { return "\(mins / 60)h" }
        if mins < 7 * 24 * 60 { return "\(mins / 1440)d" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "MMM d"
        return f.string(from: date)
    }
}

struct NotificationsPage: Decodable, Sendable {
    let notifications: [AppNotification]
    let unreadCount: Int
    let nextBefore: Int?

    enum CodingKeys: String, CodingKey {
        case notifications
        case unreadCount = "unread_count"
        case nextBefore = "next_before"
    }
}

struct NotificationsUnread: Decodable, Sendable {
    let unreadCount: Int
    enum CodingKeys: String, CodingKey { case unreadCount = "unread_count" }
}

/// POST /notifications/read with an empty body marks all of yours read.
struct MarkAllNotificationsRead: Encodable, Sendable {}
