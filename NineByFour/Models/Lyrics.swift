import Foundation

// Story 50: lyric annotations (#bars). Lyrics exist only where the song's own
// artist added them (on the web). Fans annotate one line; each annotation is
// also a #bars text post in the feed.

/// A song fans can annotate (GET /lyrics/songs, the #bars picker).
struct LyricSong: Codable, Identifiable, Hashable, Sendable {
    let trackId: Int
    let title: String
    var albumName: String?
    var albumImageUrl: String?
    var artistId: Int?
    var artistName: String?
    var annotationCount: Int?

    var id: Int { trackId }

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case albumName = "album_name"
        case albumImageUrl = "album_image_url"
        case artistId = "artist_id"
        case artistName = "artist_name"
        case annotationCount = "annotation_count"
    }
}

/// One annotation, from the lyrics page, the #bars list, or a feed post.
struct LyricAnnotation: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    var trackId: Int?
    var userId: Int?
    var postId: Int?
    var username: String?
    /// Where it sits in the current lyrics; nil when the artist removed the line.
    var lineIndex: Int?
    var lineText: String
    var body: String
    var isArtist: Bool?
    var voteCount: Int?
    var voted: Bool?
    var createdAt: String?
    var trackTitle: String?
    var albumImageUrl: String?
    var artistId: Int?
    var artistName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case trackId = "track_id"
        case userId = "user_id"
        case postId = "post_id"
        case username
        case lineIndex = "line_index"
        case lineText = "line_text"
        case body
        case isArtist = "is_artist"
        case voteCount = "vote_count"
        case voted
        case createdAt = "created_at"
        case trackTitle = "track_title"
        case albumImageUrl = "album_image_url"
        case artistId = "artist_id"
        case artistName = "artist_name"
    }
}

/// GET /lyrics/tracks/:id — the song's lyrics page.
struct LyricsPage: Codable, Sendable {
    let trackId: Int
    let title: String
    var albumName: String?
    var albumImageUrl: String?
    var artistId: Int?
    var artistName: String?
    /// Blank strings are verse breaks.
    var lines: [String]
    /// Ordered by line, the artist's own note first, then by votes.
    var annotations: [LyricAnnotation]
    /// Notes on lines the artist has since changed or removed.
    var detached: [LyricAnnotation]

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case albumName = "album_name"
        case albumImageUrl = "album_image_url"
        case artistId = "artist_id"
        case artistName = "artist_name"
        case lines, annotations, detached
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trackId = try c.decode(Int.self, forKey: .trackId)
        title = try c.decode(String.self, forKey: .title)
        albumName = try c.decodeIfPresent(String.self, forKey: .albumName)
        albumImageUrl = try c.decodeIfPresent(String.self, forKey: .albumImageUrl)
        artistId = try c.decodeIfPresent(Int.self, forKey: .artistId)
        artistName = try c.decodeIfPresent(String.self, forKey: .artistName)
        lines = try c.decodeIfPresent([String].self, forKey: .lines) ?? []
        // One bad row shouldn't blank the page.
        annotations = (try c.decodeIfPresent(LossyArray<LyricAnnotation>.self, forKey: .annotations))?.elements ?? []
        detached = (try c.decodeIfPresent(LossyArray<LyricAnnotation>.self, forKey: .detached))?.elements ?? []
    }

    /// The annotations on one line.
    func notes(onLine index: Int) -> [LyricAnnotation] {
        annotations.filter { $0.lineIndex == index }
    }
}

/// POST/DELETE /lyrics/annotations/:id/vote reply.
struct AnnotationVote: Codable, Sendable {
    let id: Int
    let voted: Bool
    let voteCount: Int

    enum CodingKeys: String, CodingKey {
        case id, voted
        case voteCount = "vote_count"
    }
}

struct AnnotateLineBody: Encodable, Sendable {
    let lineIndex: Int
    let body: String

    enum CodingKeys: String, CodingKey {
        case lineIndex = "line_index"
        case body
    }
}

enum Bars {
    static let tag = "#bars"
    static let maxNoteLength = 1000

    /// #bars as its own word, any case ("#barsoom" doesn't count).
    static func hasTag(_ text: String) -> Bool {
        text.range(of: #"(^|\s)#bars(?=\s|$|[.,!?])"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The note without the tag; the server writes `#bars “line” — note`.
    static func note(from text: String) -> String {
        text.replacingOccurrences(of: #"(^|\s)#bars(?=\s|$|[.,!?])"#, with: "$1", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isAnnotatable(_ line: String) -> Bool {
        !line.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

extension FeedPost {
    /// The #bars annotation this text post carries, if it is one.
    var lyricAnnotation: LyricAnnotation? {
        guard let id = lyricAnnotationId, let line = lyricLineText, let body = lyricBody else { return nil }
        return LyricAnnotation(
            id: id, trackId: lyricTrackId, userId: userId, postId: self.id, username: username,
            lineIndex: nil, lineText: line, body: body, isArtist: lyricIsArtist,
            voteCount: lyricVoteCount, voted: lyricVoted, createdAt: createdAt,
            trackTitle: lyricTrackTitle, albumImageUrl: lyricAlbumImageUrl,
            artistId: lyricArtistId, artistName: lyricArtistName
        )
    }
}
