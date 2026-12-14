import Foundation
import Testing
@testable import NineByFour

// Timestamped song comments from the PlayerBar.
//
// Production data couldn't be read while this was written, so these rows
// follow the column lists in nineByFourApi src/routes/songComments.js (the
// marker GETs) and src/routes/feed.ts (the song_comment_* feed columns),
// main @ 6b99bc7. Swap in captured responses when there are some.

/// Two rows of GET /feed: a song comment's auto-post, and a plain text post
/// (feed.ts sends the song_comment_* columns as null there).
private let feedJSON = #"""
[
 {"id":41,"user_id":6,"content":"commented on “Last Stop” at 1:23","post_type":"text",
  "created_at":"2026-12-13T19:02:11.000Z","username":"dre","song_comment_id":12,
  "song_comment_timestamp":83,"song_comment_content":"that bass switch-up",
  "song_comment_track_id":1,"song_comment_post_id":null,"song_comment_album_id":3,
  "song_comment_track_title":"Last Stop","song_comment_album_name":"Night Bus",
  "song_comment_album_image_url":"https://res.cloudinary.com/x/night-bus.jpg",
  "song_comment_artist_id":9,"song_comment_artist_name":"Juno Vale",
  "verified_count":0,"disputed_count":0,"follower_count":0},
 {"id":40,"user_id":2,"content":"plain post","post_type":"text",
  "created_at":"2026-12-13T18:00:00.000Z","username":"sam","song_comment_id":null,
  "song_comment_timestamp":null,"song_comment_content":null,"song_comment_track_title":null,
  "song_comment_album_name":null,"song_comment_artist_id":null,"song_comment_artist_name":null}
]
"""#

/// GET /song-comments/album/:id adds track_id and album_id to each row.
private let albumMarkersJSON = #"""
[
 {"id":12,"user_id":6,"timestamp_seconds":14,"content":"that bass switch-up",
  "created_at":"2026-12-13T19:02:11.000Z","track_id":1,"album_id":null,"username":"dre"},
 {"id":15,"user_id":2,"timestamp_seconds":200,"content":"the outro",
  "created_at":"2026-12-13T19:05:00.000Z","track_id":null,"album_id":3,"username":"sam"}
]
"""#

@MainActor
struct SongCommentDecodingTests {
    @Test func aCommentPostCarriesItsSongCard() throws {
        let posts = try JSONDecoder().decode([FeedPost].self, from: Data(feedJSON.utf8))
        let embed = try #require(posts[0].songCommentEmbed)
        #expect(embed.timestampSeconds == 83)
        #expect(embed.content == "that bass switch-up")
        #expect(embed.trackTitle == "Last Stop")
        #expect(embed.albumName == "Night Bus")
        #expect(embed.artistId == 9)
        #expect(embed.artistName == "Juno Vale")
        #expect(posts[1].songCommentEmbed == nil)
    }

    @Test func markersDecodeWithTheAlbumEndpointsExtraColumns() throws {
        let rows = try JSONDecoder().decode([SongComment].self, from: Data(albumMarkersJSON.utf8))
        #expect(rows.map(\.timestampSeconds) == [14, 200])
        #expect(rows[0].username == "dre")
    }
}

@MainActor
struct SongCommentRulesTests {
    @Test(arguments: [
        (SongCommentAnchor(liveRecordingId: 5, liveTrackIndex: 2), "/song-comments/live/5", "track_index=2"),
        (SongCommentAnchor(liveRecordingId: 5, liveTrackIndex: 0), "/song-comments/live/5", "track_index=0"),
        (SongCommentAnchor(trackId: 1, albumId: 3), "/song-comments/track/1", nil),
        (SongCommentAnchor(albumId: 3), "/song-comments/album/3", nil),
        (SongCommentAnchor(postId: 41), "/song-comments/post/41", nil),
    ] as [(SongCommentAnchor, String, String?)])
    func markersComeFromTheMostPreciseAnchor(anchor: SongCommentAnchor, path: String, query: String?) throws {
        let (endpoint, items) = try #require(anchor.markersEndpoint)
        #expect(endpoint.path == path)
        #expect(endpoint.method == .GET)
        #expect(!endpoint.requiresAuth)
        #expect(items?.map { "\($0.name)=\($0.value ?? "")" }.first == query)
    }

    @Test func noAnchorMeansNoMarkersAndNoButton() {
        #expect(SongCommentAnchor().isEmpty)
        #expect(SongCommentAnchor().markersEndpoint == nil)
    }

    @Test func postingIsAnAuthenticatedPost() {
        #expect(APIEndpoint.createSongComment.path == "/song-comments")
        #expect(APIEndpoint.createSongComment.method == .POST)
        #expect(APIEndpoint.createSongComment.requiresAuth)
    }

    @Test func timestampsReadLikeTheServersSummaryLine() {
        #expect(formatTimestamp(0) == "0:00")
        #expect(formatTimestamp(83.9) == "1:23")
        #expect(formatTimestamp(600) == "10:00")
        #expect(formatTimestamp(-4) == "0:00")
        #expect(formatTimestamp(.nan) == "0:00")
    }

    @Test func markersPastTheEndOfAClipAreNotDrawn() {
        #expect(markerFraction(timestampSeconds: 15, duration: 30) == 0.5)
        #expect(markerFraction(timestampSeconds: 200, duration: 30) == nil)
        #expect(markerFraction(timestampSeconds: 15, duration: 0) == nil)
    }

    @Test func musicPostsAreAnchoredToThePost() throws {
        let json = #"""
        {"id":77,"user_id":3,"post_type":"music","created_at":"2026-12-13T00:00:00Z",
         "music_title":"Demo","audio_url":"https://res.cloudinary.com/x/demo.mp3"}
        """#
        let post = try JSONDecoder().decode(FeedPost.self, from: Data(json.utf8))
        #expect(post.nowPlayingTrack?.commentAnchor == SongCommentAnchor(postId: 77))
    }

    @Test func liveTracksAreAnchoredToTheRecordingAndIndex() throws {
        let recording = try JSONDecoder().decode(LiveRecording.self, from: Data(#"""
        {"recording_id":5,"artist_name":"Juno Vale","title":"Live at the Roxy"}
        """#.utf8))
        let track = try JSONDecoder().decode(LiveRecordingTrack.self, from: Data(#"""
        {"track_index":0,"title":"Intro","stream_url":"https://archive.org/x/intro.mp3"}
        """#.utf8))
        let anchor = try #require(track.nowPlayingTrack(recording: recording)?.commentAnchor)
        #expect(anchor == SongCommentAnchor(liveRecordingId: 5, liveTrackIndex: 0))
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct SongCommentRequestTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        private func sentJSON(_ path: String) throws -> [String: Any] {
            let request = try #require(StubURLProtocol.requests.last { $0.url?.path == "/api\(path)" })
            let data = try #require(request.httpBodyStream.map(readAll) ?? request.httpBody)
            return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        }

        @Test func aCommentSendsItsAnchorsAndSecondThenReloadsTheMarkers() async throws {
            StubURLProtocol.stub("POST", "/song-comments", status: 201, body: #"{"id":16,"timestamp_seconds":83}"#)
            StubURLProtocol.stub("GET", "/song-comments/track/1", body: albumMarkersJSON)
            let vm = SongCommentsViewModel()

            let ok = await vm.post(
                content: "  that bass switch-up  ",
                at: 83.7,
                anchor: SongCommentAnchor(trackId: 1, albumId: 3)
            )

            #expect(ok)
            #expect(StubURLProtocol.calls == ["POST /song-comments", "GET /song-comments/track/1"])
            let request = try #require(StubURLProtocol.requests.first)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            let json = try sentJSON("/song-comments")
            #expect(json["track_id"] as? Int == 1)
            #expect(json["album_id"] as? Int == 3)
            #expect(json["timestamp_seconds"] as? Int == 83)
            #expect(json["content"] as? String == "that bass switch-up")
            // Unset anchors stay out: the server treats a sent key as meant.
            #expect(json["post_id"] == nil)
            #expect(json["live_recording_id"] == nil)
            #expect(json["live_track_index"] == nil)
            #expect(vm.markers.count == 2)
        }

        @Test func liveCommentsSendIndexZero() async throws {
            StubURLProtocol.stub("POST", "/song-comments", status: 201, body: "{}")
            StubURLProtocol.stub("GET", "/song-comments/live/5", body: "[]")
            let vm = SongCommentsViewModel()

            _ = await vm.post(content: "opener", at: 3, anchor: SongCommentAnchor(liveRecordingId: 5, liveTrackIndex: 0))

            let json = try sentJSON("/song-comments")
            #expect(json["live_recording_id"] as? Int == 5)
            #expect(json["live_track_index"] as? Int == 0)
            let markersRequest = try #require(StubURLProtocol.requests.last)
            #expect(markersRequest.url?.query == "track_index=0")
        }

        @Test func aRefusedCommentShowsTheServersReason() async {
            StubURLProtocol.stub("POST", "/song-comments", status: 400, body: #"{"message":"Comment is too long."}"#)
            let vm = SongCommentsViewModel()

            let ok = await vm.post(content: "x", at: 1, anchor: SongCommentAnchor(albumId: 3))

            #expect(!ok)
            #expect(vm.errorMessage == "Comment is too long.")
            #expect(StubURLProtocol.calls == ["POST /song-comments"])
        }

        @Test func aBlankCommentIsNeverSent() async {
            let vm = SongCommentsViewModel()

            let ok = await vm.post(content: "   ", at: 1, anchor: SongCommentAnchor(albumId: 3))

            #expect(!ok)
            #expect(StubURLProtocol.calls.isEmpty)
        }

        @Test func markersLoadWithoutSigningIn() async {
            KeychainHelper.shared.deleteToken()
            StubURLProtocol.stub("GET", "/song-comments/album/3", body: albumMarkersJSON)
            let vm = SongCommentsViewModel()

            await vm.load(anchor: SongCommentAnchor(albumId: 3))

            #expect(vm.markers.map(\.id) == [12, 15])
        }

        @Test func aFailedMarkerLoadJustLeavesNoMarkers() async {
            StubURLProtocol.stub("GET", "/song-comments/album/3", status: 500, body: #"{"message":"Failed to load comments."}"#)
            let vm = SongCommentsViewModel()

            await vm.load(anchor: SongCommentAnchor(albumId: 3))

            #expect(vm.markers.isEmpty)
            #expect(vm.errorMessage == nil)
        }

        private func readAll(_ stream: InputStream) -> Data {
            stream.open(); defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 64 * 1024)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            return data
        }
    }
}
