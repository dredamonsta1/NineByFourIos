import Foundation

// Story 50: bar breakdowns (#bars). Fans quote one line of a song and say
// what it means; each breakdown is also a #bars text post in the feed. Full
// lyrics exist only where the song's own artist added them (on the web):
// there the fan taps the line. On any other song they type it, 2 lines and
// 150 characters at most (a quote, never the lyrics).

/// A song to break down (GET /lyrics/songs).
struct LyricSong: Codable, Identifiable, Hashable, Sendable {
    let trackId: Int
    let title: String
    var albumName: String?
    var albumImageUrl: String?
    var artistId: Int?
    var artistName: String?
    var annotationCount: Int?
    /// Whether the artist added lyrics (then the fan taps the line). Older
    /// servers only listed songs with lyrics, so missing means yes.
    var hasLyrics: Bool?

    var id: Int { trackId }
    var tapsLine: Bool { hasLyrics ?? true }

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case albumName = "album_name"
        case albumImageUrl = "album_image_url"
        case artistId = "artist_id"
        case artistName = "artist_name"
        case annotationCount = "annotation_count"
        case hasLyrics = "has_lyrics"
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
    /// The Bar of the week it entered, and whether it won.
    var promptId: Int?
    var barOfWeek: Bool?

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
        case promptId = "prompt_id"
        case barOfWeek = "bar_of_week"
    }
}

/// Breakdowns of one line, for songs without lyrics (best first).
struct LineGroup: Codable, Identifiable, Sendable {
    let lineKey: String
    let lineText: String
    var annotations: [LyricAnnotation]

    var id: String { lineKey }

    enum CodingKeys: String, CodingKey {
        case lineKey = "line_key"
        case lineText = "line_text"
        case annotations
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
    /// Every breakdown grouped by line text: what songs without lyrics show.
    var groups: [LineGroup]

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case albumName = "album_name"
        case albumImageUrl = "album_image_url"
        case artistId = "artist_id"
        case artistName = "artist_name"
        case lines, annotations, detached, groups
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
        groups = (try c.decodeIfPresent(LossyArray<LineGroup>.self, forKey: .groups))?.elements ?? []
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

/// POST /lyrics/tracks/:id/annotations: `lineIndex` on a song with lyrics,
/// otherwise `lineText`. `promptId` enters a Bar of the week.
struct BreakdownBody: Encodable, Sendable {
    var lineIndex: Int?
    var lineText: String?
    let body: String
    var promptId: Int?

    enum CodingKeys: String, CodingKey {
        case lineIndex = "line_index"
        case lineText = "line_text"
        case body
        case promptId = "prompt_id"
    }

    // Leave out what isn't set: the server reads a present line_text as typed.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(lineIndex, forKey: .lineIndex)
        try c.encodeIfPresent(lineText, forKey: .lineText)
        try c.encode(body, forKey: .body)
        try c.encodeIfPresent(promptId, forKey: .promptId)
    }
}

enum Bars {
    static let tag = "#bars"
    static let maxNoteLength = 1000
    static let maxQuoteLength = 150
    static let maxQuoteLines = 2

    static func isAnnotatable(_ line: String) -> Bool {
        !line.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The check the server makes on a typed quote: nil when fine, else why not.
    static func quoteProblem(_ text: String) -> String? {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if lines.isEmpty { return "Type the line you're breaking down." }
        if lines.count > maxQuoteLines { return "Quote at most \(maxQuoteLines) lines." }
        let joined = lines
            .map { $0.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression) }
            .joined(separator: "\n")
        if joined.count > maxQuoteLength { return "Quote at most \(maxQuoteLength) characters." }
        return nil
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
            artistId: lyricArtistId, artistName: lyricArtistName,
            promptId: lyricPromptId, barOfWeek: lyricBarOfWeek
        )
    }

    /// The Bar of the week this post announces, if it's a prompt post.
    var barPrompt: BarPrompt? {
        guard let id = barPromptId, let title = barPromptTitle else { return nil }
        return BarPrompt(id: id, title: title, endsAt: barPromptEndsAt, entryCount: barPromptEntryCount)
    }
}
