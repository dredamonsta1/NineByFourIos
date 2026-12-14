import Foundation

// Timestamped song comments: a comment pegged to a second of whatever is
// playing. Posting one also makes a feed post ("commented on “X” at 1:23")
// with the comment embedded, the same as the web PlayerBar
// (nineByFourApi src/routes/songComments.js).

/// One comment, as GET /song-comments/{post,album,track,live}/:id return it.
/// The album and live endpoints add more columns; only these are used.
struct SongComment: Codable, Identifiable, Sendable, Equatable {
    let id: Int
    let userId: Int
    let timestampSeconds: Int
    let content: String
    let createdAt: String?
    let username: String?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case timestampSeconds = "timestamp_seconds"
        case content
        case createdAt = "created_at"
        case username
    }
}

/// What a comment is pinned to. The server needs at least one. When several
/// are known, the most precise one decides where the markers come from, in
/// the same order as the web: live recording, track, album, post.
struct SongCommentAnchor: Sendable, Equatable {
    var postId: Int?
    var trackId: Int?
    var albumId: Int?
    var liveRecordingId: Int?
    var liveTrackIndex: Int?

    var isEmpty: Bool {
        postId == nil && trackId == nil && albumId == nil && liveRecordingId == nil
    }

    /// Where this track's existing comments live, for the seek-bar markers.
    var markersEndpoint: (APIEndpoint, [URLQueryItem]?)? {
        if let liveRecordingId {
            let query = liveTrackIndex.map { [URLQueryItem(name: "track_index", value: String($0))] }
            return (.songCommentsForLive(recordingId: liveRecordingId), query)
        }
        if let trackId { return (.songCommentsForTrack(id: trackId), nil) }
        if let albumId { return (.songCommentsForAlbum(id: albumId), nil) }
        if let postId { return (.songCommentsForPost(id: postId), nil) }
        return nil
    }
}

/// POST /song-comments. Unset anchors are left out of the JSON.
struct NewSongComment: Encodable, Sendable {
    let postId: Int?
    let trackId: Int?
    let albumId: Int?
    let liveRecordingId: Int?
    let liveTrackIndex: Int?
    let timestampSeconds: Int
    let content: String

    init(anchor: SongCommentAnchor, timestampSeconds: Int, content: String) {
        postId = anchor.postId
        trackId = anchor.trackId
        albumId = anchor.albumId
        liveRecordingId = anchor.liveRecordingId
        liveTrackIndex = anchor.liveTrackIndex
        self.timestampSeconds = timestampSeconds
        self.content = content
    }

    enum CodingKeys: String, CodingKey {
        case postId = "post_id"
        case trackId = "track_id"
        case albumId = "album_id"
        case liveRecordingId = "live_recording_id"
        case liveTrackIndex = "live_track_index"
        case timestampSeconds = "timestamp_seconds"
        case content
    }
}

enum SongCommentsAPI {
    static func comments(for anchor: SongCommentAnchor) async throws -> [SongComment] {
        guard let (endpoint, query) = anchor.markersEndpoint else { return [] }
        let rows: LossyArray<SongComment> = try await APIClient.shared.request(
            endpoint: endpoint,
            queryItems: query
        )
        return rows.elements
    }

    static func post(_ comment: NewSongComment) async throws {
        try await APIClient.shared.requestVoid(endpoint: .createSongComment, body: comment)
    }

    /// The server's limit on a comment's length.
    static let maxLength = 1000
}

/// "1:23" for 83 seconds. Matches the server's summary line and the web.
func formatTimestamp(_ seconds: Double) -> String {
    let total = max(0, Int(seconds.isFinite ? seconds : 0))
    return "\(total / 60):" + String(format: "%02d", total % 60)
}

/// Where a marker sits along the seek bar, 0...1. Nil when it can't be
/// drawn: no length yet, or a comment past the end (a comment left on the
/// full song shows up on the album, but a 30s sample can't reach it).
func markerFraction(timestampSeconds: Int, duration: Double) -> Double? {
    guard duration > 0, duration.isFinite else { return nil }
    let t = Double(timestampSeconds)
    guard t >= 0, t <= duration else { return nil }
    return t / duration
}

// MARK: - The feed post a comment makes

/// The card drawn on a song comment's feed post. The feed (GET /feed) joins
/// these onto text posts that have a song_comment_id.
struct SongCommentEmbed: Equatable, Sendable {
    let timestampSeconds: Int
    let content: String
    let trackTitle: String?
    let albumName: String?
    let albumImageUrl: String?
    let artistId: Int?
    let artistName: String?
}

extension FeedPost {
    var songCommentEmbed: SongCommentEmbed? {
        guard songCommentId != nil, let ts = songCommentTimestamp, let content = songCommentContent else {
            return nil
        }
        return SongCommentEmbed(
            timestampSeconds: ts,
            content: content,
            trackTitle: songCommentTrackTitle,
            albumName: songCommentAlbumName,
            albumImageUrl: songCommentAlbumImageUrl,
            artistId: songCommentArtistId,
            artistName: songCommentArtistName
        )
    }
}
