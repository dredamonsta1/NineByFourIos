import Foundation

enum PostType: String, Codable, Sendable {
    case text
    case image
    case video
    case music
    /// An artist's album drop (Story 49). Only sent when the feed is fetched
    /// with include=album.
    case album
}

struct FeedPost: Codable, Identifiable, Sendable {
    let id: Int
    let userId: Int
    var content: String?
    var imageUrl: String?
    var caption: String?
    var videoUrl: String?
    var videoType: String?
    /// MP4 of the same upload (Story 31) — Chrome records WebM, which iOS can't play.
    var playbackUrl: String?
    let postType: PostType
    let createdAt: String
    var username: String?
    // The author's photo and follower count (GET /api/feed). The count is
    // raw; the card hides it below PublicCount.threshold.
    var profileImage: String?
    var followerCount: Int?

    // Music post fields
    var musicTitle: String?
    var audioUrl: String?
    var streamUrl: String?
    var platform: String?

    // Agent post fields
    var isAgentPost: Bool?
    var provenanceUrls: [String]?
    var agentId: Int?
    var verifiedCount: Int?
    var disputedCount: Int?

    // Album drop fields (Story 49)
    var albumId: Int?
    var albumName: String?
    var albumImageUrl: String?
    var releaseType: String?
    var releaseDate: String?
    var artistId: Int?
    var artistName: String?
    var artistImageUrl: String?
    /// The artist is in the viewer's Top 20; the server pins these on top.
    var isFanDrop: Bool?

    // #bars lyric annotation fields (Story 50), on text posts only. Builds
    // before these show the post's plain text, which reads the same.
    var lyricAnnotationId: Int?
    var lyricTrackId: Int?
    var lyricLineText: String?
    var lyricBody: String?
    var lyricTrackTitle: String?
    var lyricAlbumImageUrl: String?
    var lyricArtistId: Int?
    var lyricArtistName: String?
    var lyricIsArtist: Bool?
    var lyricVoteCount: Int?
    var lyricVoted: Bool?
    var lyricPromptId: Int?
    var lyricBarOfWeek: Bool?

    // Bar of the week prompt posts (from the StanBox account).
    var barPromptId: Int?
    var barPromptTitle: String?
    var barPromptEndsAt: String?
    var barPromptEntryCount: Int?

    // Timestamped song comment fields, on text posts only. The post's own
    // text ("commented on “X” at 1:23") still reads right without them.
    var songCommentId: Int?
    var songCommentTimestamp: Int?
    var songCommentContent: String?
    var songCommentTrackTitle: String?
    var songCommentAlbumName: String?
    var songCommentAlbumImageUrl: String?
    var songCommentArtistId: Int?
    var songCommentArtistName: String?

    /// Post ids are per type (a text post and an image post can share one),
    /// and album post ids are album ids, so lists key on type + id.
    var feedKey: String { "\(postType.rawValue)-\(id)" }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case content
        case imageUrl = "image_url"
        case caption
        case videoUrl = "video_url"
        case videoType = "video_type"
        case playbackUrl = "playback_url"
        case postType = "post_type"
        case createdAt = "created_at"
        case username
        case profileImage = "profile_image"
        case followerCount = "follower_count"
        case musicTitle = "music_title"
        case audioUrl = "audio_url"
        case streamUrl = "stream_url"
        case platform
        case isAgentPost = "is_agent_post"
        case provenanceUrls = "provenance_urls"
        case agentId = "agent_id"
        case verifiedCount = "verified_count"
        case disputedCount = "disputed_count"
        case albumId = "album_id"
        case albumName = "album_name"
        case albumImageUrl = "album_image_url"
        case releaseType = "release_type"
        case releaseDate = "release_date"
        case artistId = "artist_id"
        case artistName = "artist_name"
        case artistImageUrl = "artist_image_url"
        case isFanDrop = "is_fan_drop"
        case lyricAnnotationId = "lyric_annotation_id"
        case lyricTrackId = "lyric_track_id"
        case lyricLineText = "lyric_line_text"
        case lyricBody = "lyric_body"
        case lyricTrackTitle = "lyric_track_title"
        case lyricAlbumImageUrl = "lyric_album_image_url"
        case lyricArtistId = "lyric_artist_id"
        case lyricArtistName = "lyric_artist_name"
        case lyricIsArtist = "lyric_is_artist"
        case lyricVoteCount = "lyric_vote_count"
        case lyricVoted = "lyric_voted"
        case lyricPromptId = "lyric_prompt_id"
        case lyricBarOfWeek = "lyric_bar_of_week"
        case barPromptId = "bar_prompt_id"
        case barPromptTitle = "bar_prompt_title"
        case barPromptEndsAt = "bar_prompt_ends_at"
        case barPromptEntryCount = "bar_prompt_entry_count"
        case songCommentId = "song_comment_id"
        case songCommentTimestamp = "song_comment_timestamp"
        case songCommentContent = "song_comment_content"
        case songCommentTrackTitle = "song_comment_track_title"
        case songCommentAlbumName = "song_comment_album_name"
        case songCommentAlbumImageUrl = "song_comment_album_image_url"
        case songCommentArtistId = "song_comment_artist_id"
        case songCommentArtistName = "song_comment_artist_name"
    }
}
