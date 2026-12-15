import Foundation

// Anything that can play through AudioPlayer. Decoupled from any single
// content type — FeedPost, Purchase, and future preview clips all fit
// through this abstraction. The `id` is a stable identity string
// (e.g. "feed-post-42", "album-123") so views can check "is the current
// player playing me?" without knowing what kind of source it is.
struct NowPlayingTrack: Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String?
    let artworkUrl: String?
    let audioUrl: URL
    /// What a timestamped comment on this track is pinned to. Nil means the
    /// player offers no comment button (nothing on the server to attach to).
    var commentAnchor: SongCommentAnchor? = nil
    /// When `audioUrl` stops working, for signed links. With
    /// `refreshAudioUrl`, the player fetches a new link just before playing
    /// a track whose link is about to run out.
    var audioUrlExpiresAt: Date? = nil
    var refreshAudioUrl: (@Sendable () async throws -> URL)? = nil
}

// Written out because the refresh closure can't be compared: two tracks are
// the same when everything else matches.
extension NowPlayingTrack: Equatable {
    static func == (lhs: NowPlayingTrack, rhs: NowPlayingTrack) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title && lhs.subtitle == rhs.subtitle
            && lhs.artworkUrl == rhs.artworkUrl && lhs.audioUrl == rhs.audioUrl
            && lhs.commentAnchor == rhs.commentAnchor && lhs.audioUrlExpiresAt == rhs.audioUrlExpiresAt
    }
}

// Builders for each source, so the id scheme and comment anchors live in one
// place (and can be tested) instead of inside the buttons that play them.
extension NowPlayingTrack {
    /// A StanBox-uploaded album's 30s preview (GET /albums/:id/preview).
    static func albumPreview(_ response: AlbumPreviewResponse, album: Album, url: URL) -> NowPlayingTrack {
        NowPlayingTrack(
            id: "preview-\(album.albumId)",
            title: (response.albumName ?? album.albumName) + " · Preview",
            subtitle: nil,
            artworkUrl: response.albumImageUrl ?? album.albumImageUrl,
            audioUrl: url,
            // The clip is cut from one track; pin comments to it when the
            // server says which, as the web does.
            commentAnchor: SongCommentAnchor(trackId: response.sourceTrackId, albumId: album.albumId)
        )
    }

    /// An Apple Music sample of a catalog release.
    static func appleSample(_ response: AppleSampleResponse, album: Album, url: URL) -> NowPlayingTrack {
        NowPlayingTrack(
            id: "sample-\(album.albumId)",
            title: (response.trackName ?? album.albumName) + " · Sample",
            subtitle: album.albumName,
            artworkUrl: album.albumImageUrl ?? response.albumArtUrl,
            audioUrl: url,
            commentAnchor: SongCommentAnchor(albumId: album.albumId)
        )
    }

    /// A bought album, streamed from the Library tab.
    static func libraryAlbum(_ purchase: Purchase, url: URL) -> NowPlayingTrack {
        NowPlayingTrack(
            id: "album-\(purchase.albumId)",
            title: purchase.albumName ?? "Album",
            subtitle: purchase.artistName,
            artworkUrl: purchase.albumImageUrl,
            audioUrl: url,
            commentAnchor: SongCommentAnchor(albumId: purchase.albumId)
        )
    }
}

extension FeedPost {
    // Bridges a music FeedPost into the generic NowPlayingTrack surface.
    // Returns nil for posts without a playable `audio_url` (e.g. YouTube
    // videos routed elsewhere, or plain text posts).
    var nowPlayingTrack: NowPlayingTrack? {
        guard let raw = audioUrl, let url = URL(string: raw) else { return nil }
        return NowPlayingTrack(
            id: "feed-post-\(id)",
            title: musicTitle ?? "Music post",
            subtitle: username,
            artworkUrl: imageUrl,
            audioUrl: url,
            commentAnchor: SongCommentAnchor(postId: id)
        )
    }
}
