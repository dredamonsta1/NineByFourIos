import Foundation

// Playing a bought album from the Library, the way the web Library does
// (9by4app src/pages/Library/Library.jsx handlePlay):
//   1. GET /albums/:id/tracks
//   2. tracks with audio → a signed GET /tracks/:id/stream each, played as a
//      queue in position order; a track whose link can't be had is skipped
//   3. no track has audio → the album's single file, GET /albums/:id/stream
// Before this, iOS only did step 3, so an album uploaded track by track
// (no album-level file) couldn't be played at all: the server says "No
// audio file is attached to this album."

/// GET /albums/:id/tracks
struct AlbumTracksResponse: Codable, Sendable {
    let albumId: Int
    let albumName: String?
    let albumImageUrl: String?
    let tracks: [AlbumTrack]

    enum CodingKeys: String, CodingKey {
        case albumId = "album_id"
        case albumName = "album_name"
        case albumImageUrl = "album_image_url"
        case tracks
    }
}

struct AlbumTrack: Codable, Sendable, Equatable {
    let trackId: Int
    let position: Int?
    let title: String
    let hasAudio: Bool

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case position
        case title
        case hasAudio = "has_audio"
    }
}

/// GET /tracks/:id/stream
struct TrackStreamResponse: Codable, Sendable {
    let trackId: Int
    let title: String?
    let url: String
    /// Unix seconds. Stream links last an hour.
    let expiresAt: Int?

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case url
        case expiresAt = "expires_at"
    }
}

enum LibraryPlaybackError: LocalizedError, Equatable {
    case nothingPlayable

    var errorDescription: String? {
        "No playable audio on this album yet."
    }
}

enum LibraryPlayback {
    /// Ids for a Library album's tracks: "album-7" for a single-file album,
    /// "album-7-track-31" for a track of it.
    static func trackId(albumId: Int, trackId: Int) -> String { "album-\(albumId)-track-\(trackId)" }

    /// Whether a player track id belongs to this album, single file or track.
    /// Exact prefixes, so album 1 never claims album 12's tracks.
    static func isFromAlbum(_ playerTrackId: String?, albumId: Int) -> Bool {
        guard let playerTrackId else { return false }
        return playerTrackId == "album-\(albumId)" || playerTrackId.hasPrefix("album-\(albumId)-track-")
    }

    /// The queue for a bought album. Throws `LibraryPlaybackError` when the
    /// album has nothing playable, or an `APIError` from the server.
    static func queue(for purchase: Purchase) async throws -> [NowPlayingTrack] {
        let listing: AlbumTracksResponse = try await APIClient.shared.request(
            endpoint: .albumTracks(id: purchase.albumId)
        )
        let playable = listing.tracks
            .filter(\.hasAudio)
            .sorted { ($0.position ?? .max) < ($1.position ?? .max) }

        guard !playable.isEmpty else { return [try await albumFile(for: purchase)] }

        // Fetched together, put back in position order. A track whose link
        // fails is left out rather than failing the whole album, as on the web.
        let fetched = await withTaskGroup(of: (Int, NowPlayingTrack?).self) { group in
            for (index, track) in playable.enumerated() {
                group.addTask {
                    (index, try? await Self.streamTrack(track, of: purchase, albumImageUrl: listing.albumImageUrl))
                }
            }
            var out: [(Int, NowPlayingTrack)] = []
            for await (index, item) in group { if let item { out.append((index, item)) } }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
        guard !fetched.isEmpty else { throw LibraryPlaybackError.nothingPlayable }
        return fetched
    }

    /// The album's single file (older uploads).
    private static func albumFile(for purchase: Purchase) async throws -> NowPlayingTrack {
        do {
            let response: AlbumStreamResponse = try await APIClient.shared.request(
                endpoint: .albumStream(id: purchase.albumId)
            )
            guard let url = URL(string: response.url) else { throw LibraryPlaybackError.nothingPlayable }
            return .libraryAlbum(purchase, url: url)
        } catch let APIError.httpError(statusCode, _) where statusCode == 404 {
            // "No audio file is attached to this album."
            throw LibraryPlaybackError.nothingPlayable
        }
    }

    private static func streamTrack(_ track: AlbumTrack, of purchase: Purchase, albumImageUrl: String?) async throws -> NowPlayingTrack {
        let first = try await fetchStream(trackId: track.trackId)
        return NowPlayingTrack(
            id: trackId(albumId: purchase.albumId, trackId: track.trackId),
            title: track.title,
            subtitle: purchase.artistName,
            artworkUrl: purchase.albumImageUrl ?? albumImageUrl,
            audioUrl: first.url,
            commentAnchor: SongCommentAnchor(trackId: track.trackId, albumId: purchase.albumId),
            audioUrlExpiresAt: first.expiresAt,
            // Links last an hour; a long album, or one paused partway, would
            // otherwise reach tracks whose links have run out.
            refreshAudioUrl: { try await fetchStream(trackId: track.trackId).url }
        )
    }

    private static func fetchStream(trackId: Int) async throws -> (url: URL, expiresAt: Date?) {
        let response: TrackStreamResponse = try await APIClient.shared.request(endpoint: .trackStream(id: trackId))
        guard let url = URL(string: response.url) else { throw URLError(.badURL) }
        return (url, response.expiresAt.map { Date(timeIntervalSince1970: TimeInterval($0)) })
    }
}
