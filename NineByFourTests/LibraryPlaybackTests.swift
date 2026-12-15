import Foundation
import Testing
@testable import NineByFour

// Story 56: the Library plays an album track by track when the artist
// uploaded tracks, and the album's single file otherwise, like the web.
//
// Response shapes follow nineByFourApi src/routes/albums.ts (GET /:id/tracks,
// GET /:id/stream) and src/routes/tracks.ts (GET /:id/stream), main @ 316e29a.

private let purchaseJSON = #"""
{"id":8,"album_id":7,"artist_id":9,"album_name":"Night Bus","artist_name":"Juno Vale",
 "album_image_url":"https://res.cloudinary.com/demo/image/upload/nb.jpg"}
"""#

/// Three tracks, out of order, one without audio.
private let tracksJSON = #"""
{"album_id":7,"album_name":"Night Bus","artist_id":9,"album_image_url":"https://res.cloudinary.com/demo/image/upload/nb.jpg",
 "tracks":[
  {"track_id":32,"album_id":7,"position":2,"title":"Last Stop","duration_seconds":201,"audio_format":"mp3","has_audio":true},
  {"track_id":31,"album_id":7,"position":1,"title":"Night Bus","duration_seconds":188,"audio_format":"mp3","has_audio":true},
  {"track_id":33,"album_id":7,"position":3,"title":"Interlude","duration_seconds":40,"audio_format":null,"has_audio":false}
 ]}
"""#

private func trackStreamJSON(_ id: Int, path: String, expiresAt: Int = 1_797_400_000) -> String {
    #"{"track_id":\#(id),"album_id":7,"album_name":"Night Bus","artist_id":9,"album_image_url":null,"title":"t","position":1,"url":"https://stub.test/api\#(path)","expires_at":\#(expiresAt),"format":"mp3"}"#
}

private let albumStreamJSON = #"""
{"album_id":7,"album_name":"Night Bus","artist_id":9,"album_image_url":null,"url":"https://stub.test/api/audio/album.mp3","expires_at":1797400000,"format":"mp3"}
"""#

@MainActor
private func purchase() throws -> Purchase {
    try JSONDecoder().decode(Purchase.self, from: Data(purchaseJSON.utf8))
}

@MainActor
struct LibraryPlaybackRulesTests {
    @Test func albumTracksArePublicAndTrackStreamsNeedSignIn() {
        #expect(APIEndpoint.albumTracks(id: 7).path == "/albums/7/tracks")
        #expect(!APIEndpoint.albumTracks(id: 7).requiresAuth)
        #expect(APIEndpoint.trackStream(id: 31).path == "/tracks/31/stream")
        #expect(APIEndpoint.trackStream(id: 31).requiresAuth)
        #expect(APIEndpoint.trackStream(id: 31).method == .GET)
    }

    @Test func theRowKnowsWhichAlbumIsPlaying() {
        #expect(LibraryPlayback.isFromAlbum("album-7", albumId: 7))
        #expect(LibraryPlayback.isFromAlbum("album-7-track-31", albumId: 7))
        // Album 1 must not light up for album 12 or its tracks.
        #expect(!LibraryPlayback.isFromAlbum("album-12", albumId: 1))
        #expect(!LibraryPlayback.isFromAlbum("album-12-track-3", albumId: 1))
        #expect(!LibraryPlayback.isFromAlbum("sample-7", albumId: 7))
        #expect(!LibraryPlayback.isFromAlbum(nil, albumId: 7))
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct LibraryPlaybackQueueTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        @Test func anAlbumUploadedAsTracksPlaysThemInOrder() async throws {
            StubURLProtocol.stub("GET", "/albums/7/tracks", body: tracksJSON)
            StubURLProtocol.stub("GET", "/tracks/31/stream", body: trackStreamJSON(31, path: "/audio/31.mp3"))
            StubURLProtocol.stub("GET", "/tracks/32/stream", body: trackStreamJSON(32, path: "/audio/32.mp3"))

            let queue = try await LibraryPlayback.queue(for: try purchase())

            #expect(queue.map(\.title) == ["Night Bus", "Last Stop"])
            #expect(queue.map(\.id) == ["album-7-track-31", "album-7-track-32"])
            #expect(queue.map(\.audioUrl.path) == ["/api/audio/31.mp3", "/api/audio/32.mp3"])
            #expect(queue[0].subtitle == "Juno Vale")
            #expect(queue[0].commentAnchor == SongCommentAnchor(trackId: 31, albumId: 7))
            #expect(queue[0].audioUrlExpiresAt == Date(timeIntervalSince1970: 1_797_400_000))
            #expect(queue[0].refreshAudioUrl != nil)
            // The track without audio isn't asked for, and neither is the album file.
            let calls = Set(StubURLProtocol.calls)
            #expect(calls == ["GET /albums/7/tracks", "GET /tracks/31/stream", "GET /tracks/32/stream"])
            // Track links are purchase-gated: the token goes with them.
            let streamRequest = try #require(StubURLProtocol.requests.first { $0.url?.path == "/api/tracks/31/stream" })
            #expect(streamRequest.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        }

        @Test func anAlbumWithOneFilePlaysThatFile() async throws {
            StubURLProtocol.stub("GET", "/albums/7/tracks", body: #"{"album_id":7,"tracks":[]}"#)
            StubURLProtocol.stub("GET", "/albums/7/stream", body: albumStreamJSON)

            let queue = try await LibraryPlayback.queue(for: try purchase())

            #expect(queue.map(\.id) == ["album-7"])
            #expect(queue[0].audioUrl.path == "/api/audio/album.mp3")
            #expect(StubURLProtocol.calls == ["GET /albums/7/tracks", "GET /albums/7/stream"])
        }

        @Test func tracksWithoutAudioFallBackToTheAlbumFile() async throws {
            StubURLProtocol.stub("GET", "/albums/7/tracks", body: #"""
            {"album_id":7,"tracks":[{"track_id":33,"position":1,"title":"Interlude","has_audio":false}]}
            """#)
            StubURLProtocol.stub("GET", "/albums/7/stream", body: albumStreamJSON)

            let queue = try await LibraryPlayback.queue(for: try purchase())

            #expect(queue.map(\.id) == ["album-7"])
            #expect(!StubURLProtocol.calls.contains("GET /tracks/33/stream"))
        }

        @Test func aTrackWhoseLinkFailsIsSkipped() async throws {
            StubURLProtocol.stub("GET", "/albums/7/tracks", body: tracksJSON)
            StubURLProtocol.stub("GET", "/tracks/31/stream", status: 500, body: #"{"error":"Failed to build stream URL."}"#)
            StubURLProtocol.stub("GET", "/tracks/32/stream", body: trackStreamJSON(32, path: "/audio/32.mp3"))

            let queue = try await LibraryPlayback.queue(for: try purchase())

            #expect(queue.map(\.title) == ["Last Stop"])
        }

        @Test func noPlayableTrackLinksIsAClearError() async throws {
            StubURLProtocol.stub("GET", "/albums/7/tracks", body: tracksJSON)
            StubURLProtocol.stub("GET", "/tracks/31/stream", status: 403, body: #"{"message":"Purchase required."}"#)
            StubURLProtocol.stub("GET", "/tracks/32/stream", status: 403, body: #"{"message":"Purchase required."}"#)

            await #expect(throws: LibraryPlaybackError.nothingPlayable) {
                try await LibraryPlayback.queue(for: try purchase())
            }
        }

        @Test func anAlbumWithNoAudioAtAllSaysSo() async throws {
            // What iOS used to hit for every track-uploaded album.
            StubURLProtocol.stub("GET", "/albums/7/tracks", body: #"{"album_id":7,"tracks":[]}"#)
            StubURLProtocol.stub("GET", "/albums/7/stream", status: 404, body: #"{"message":"No audio file is attached to this album."}"#)

            await #expect(throws: LibraryPlaybackError.nothingPlayable) {
                try await LibraryPlayback.queue(for: try purchase())
            }
            #expect(LibraryPlaybackError.nothingPlayable.errorDescription == "No playable audio on this album yet.")
        }

        @Test func theRefreshFetchesANewLinkForThatTrack() async throws {
            StubURLProtocol.stub("GET", "/albums/7/tracks", body: tracksJSON)
            StubURLProtocol.stub("GET", "/tracks/31/stream", body: trackStreamJSON(31, path: "/audio/31.mp3"))
            StubURLProtocol.stub("GET", "/tracks/32/stream", body: trackStreamJSON(32, path: "/audio/32.mp3"))
            let queue = try await LibraryPlayback.queue(for: try purchase())

            StubURLProtocol.stub("GET", "/tracks/32/stream", body: trackStreamJSON(32, path: "/audio/32-fresh.mp3"))
            // Two steps: calling #require's result directly crashes the
            // Swift 6.3 compiler (ConstraintSystem assertion).
            let refresh = try #require(queue[1].refreshAudioUrl)
            let fresh = try await refresh()

            #expect(fresh.path == "/api/audio/32-fresh.mp3")
        }
    }

    /// The player side: expired links are replaced before playing, and a skip
    /// during a download doesn't wipe out the new track.
    @MainActor
    @Suite(.serialized)
    struct LibraryPlayerTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        private func track(_ name: String, expiresIn: TimeInterval? = nil, refreshTo: String? = nil) -> NowPlayingTrack {
            NowPlayingTrack(
                id: name, title: name, subtitle: nil, artworkUrl: nil,
                audioUrl: URL(string: "https://stub.test/api/audio/\(name).wav")!,
                audioUrlExpiresAt: expiresIn.map { Date().addingTimeInterval($0) },
                refreshAudioUrl: refreshTo.map { path in { URL(string: "https://stub.test/api\(path)")! } }
            )
        }

        @Test func aLinkAboutToExpireIsReplacedBeforePlaying() async {
            StubURLProtocol.stub("GET", "/audio/fresh.wav", data: silentWAV(seconds: 2), contentType: "audio/wav")
            let player = AudioPlayer()
            defer { Task { await player.stop() } }

            await player.play(track: track("stale", expiresIn: 30, refreshTo: "/audio/fresh.wav"))

            #expect(player.isPlaying)
            #expect(StubURLProtocol.calls == ["GET /audio/fresh.wav"])
        }

        @Test func aLinkWithTimeLeftIsUsedAsIs() async throws {
            let url = try await AudioPlayer.playableURL(
                for: track("ok", expiresIn: 3000, refreshTo: "/audio/never.wav")
            )
            #expect(url.path == "/api/audio/ok.wav")
        }

        @Test func aFailedRefreshFallsBackToTheOldLink() async throws {
            var t = track("old", expiresIn: 10)
            t.refreshAudioUrl = { throw URLError(.notConnectedToInternet) }
            let url = try await AudioPlayer.playableURL(for: t)
            #expect(url.path == "/api/audio/old.wav")
        }

        @Test func skippingDuringADownloadKeepsTheNewTrack() async throws {
            StubURLProtocol.stub("GET", "/audio/slow.wav", data: silentWAV(seconds: 2), contentType: "audio/wav", delay: 0.8)
            StubURLProtocol.stub("GET", "/audio/next.wav", data: silentWAV(seconds: 4), contentType: "audio/wav")
            let player = AudioPlayer()
            defer { Task { await player.stop() } }

            let starting = Task { await player.play(queue: [track("slow"), track("next")]) }
            try await Task.sleep(for: .milliseconds(150))
            await player.next()
            await starting.value

            // Before the fix, the cancelled slow download set currentTrack to nil.
            #expect(player.currentTrack?.id == "next")
            #expect(player.isPlaying)
            #expect(player.errorMessage == nil)
        }
    }
}
