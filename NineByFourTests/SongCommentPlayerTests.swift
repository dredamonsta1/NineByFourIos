import Foundation
import Testing
@testable import NineByFour

// The player side of song comments: which tracks get the button and where
// their comments pin, what happens to the bar's state when the track
// changes, and the seeking AudioPlayer gained for the seek bar.

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

private let album = #"{"album_id":3,"artist_id":9,"album_name":"Night Bus","album_image_url":"https://x/nb.jpg"}"#
private let url = URL(string: "https://cdn.test/clip.mp3")!

/// Polls until `condition` holds or `timeout` passes. Audio runs in real
/// time, so these tests wait on what the player reports, not a fixed sleep.
@MainActor
private func waitUntil(timeout: Double = 6, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return condition()
}

/// A WAV of silence: 16-bit mono PCM at 44.1 kHz.
private func silentWAV(seconds: Double) -> Data {
    let sampleRate: UInt32 = 44_100
    let frames = UInt32(Double(sampleRate) * seconds)
    let dataSize = frames * 2
    var d = Data()
    func le<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    d.append(contentsOf: Array("RIFF".utf8)); le(UInt32(36 + dataSize))
    d.append(contentsOf: Array("WAVE".utf8))
    d.append(contentsOf: Array("fmt ".utf8)); le(UInt32(16)); le(UInt16(1)); le(UInt16(1))
    le(sampleRate); le(sampleRate * 2); le(UInt16(2)); le(UInt16(16))
    d.append(contentsOf: Array("data".utf8)); le(dataSize)
    d.append(Data(count: Int(dataSize)))
    return d
}

// MARK: - Where each source's comments pin

@MainActor
struct SongCommentAnchorSourceTests {
    @Test func storyPreviewsPinToTheirSourceTrackAndAlbum() throws {
        let response = try decode(AlbumPreviewResponse.self, #"""
        {"album_id":3,"album_name":"Night Bus","source_track_id":1,"url":"https://cdn.test/p.mp3"}
        """#)
        let track = NowPlayingTrack.albumPreview(response, album: try decode(Album.self, album), url: url)
        #expect(track.id == "preview-3")
        #expect(track.commentAnchor == SongCommentAnchor(trackId: 1, albumId: 3))
    }

    @Test func aPreviewWithNoSourceTrackStillPinsToTheAlbum() throws {
        let response = try decode(AlbumPreviewResponse.self, #"{"album_id":3,"url":"https://cdn.test/p.mp3"}"#)
        let track = NowPlayingTrack.albumPreview(response, album: try decode(Album.self, album), url: url)
        #expect(track.commentAnchor == SongCommentAnchor(albumId: 3))
    }

    @Test func appleSamplesPinToTheAlbum() throws {
        let response = try decode(AppleSampleResponse.self, #"""
        {"preview_url":"https://audio.apple.test/s.m4a","track_name":"Last Stop","provider":"apple"}
        """#)
        let track = NowPlayingTrack.appleSample(response, album: try decode(Album.self, album), url: url)
        #expect(track.id == "sample-3")
        #expect(track.title == "Last Stop · Sample")
        #expect(track.commentAnchor == SongCommentAnchor(albumId: 3))
    }

    @Test func libraryAlbumsPinToTheAlbum() throws {
        let purchase = try decode(Purchase.self, #"{"id":8,"album_id":3,"artist_id":9,"album_name":"Night Bus"}"#)
        let track = NowPlayingTrack.libraryAlbum(purchase, url: url)
        #expect(track.id == "album-3")
        #expect(track.commentAnchor == SongCommentAnchor(albumId: 3))
    }
}

// MARK: - The comment button

@MainActor
struct CommentButtonTests {
    private func track(_ anchor: SongCommentAnchor?) -> NowPlayingTrack {
        NowPlayingTrack(id: "t", title: "Last Stop", subtitle: nil, artworkUrl: nil, audioUrl: url, commentAnchor: anchor)
    }

    @Test func showsForASignedInListenerOnAnAnchoredTrack() {
        #expect(SongCommentsViewModel.showsCommentButton(for: track(SongCommentAnchor(albumId: 3)), isSignedIn: true))
    }

    @Test func hiddenWhenSignedOut() {
        #expect(!SongCommentsViewModel.showsCommentButton(for: track(SongCommentAnchor(albumId: 3)), isSignedIn: false))
    }

    @Test func hiddenWhenThereIsNothingToPinTo() {
        #expect(!SongCommentsViewModel.showsCommentButton(for: track(nil), isSignedIn: true))
        #expect(!SongCommentsViewModel.showsCommentButton(for: track(SongCommentAnchor()), isSignedIn: true))
        #expect(!SongCommentsViewModel.showsCommentButton(for: nil, isSignedIn: true))
    }

    @Test func theSheetFreezesTheTimeItWasOpenedAt() {
        let vm = SongCommentsViewModel()
        vm.openComposer(for: track(SongCommentAnchor(albumId: 3)), at: 83.6)
        #expect(vm.composer?.seconds == 83.6)
        #expect(vm.composer?.anchor == SongCommentAnchor(albumId: 3))
        #expect(vm.composer?.trackTitle == "Last Stop")
    }

    @Test func noSheetForATrackWithNothingToPinTo() {
        let vm = SongCommentsViewModel()
        vm.openComposer(for: track(nil), at: 10)
        #expect(vm.composer == nil)
    }
}

// MARK: - Bar state across track changes, and audio

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct SongCommentTrackChangeTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        private let twoMarkers = #"""
        [{"id":12,"user_id":6,"timestamp_seconds":14,"content":"bass","username":"dre"},
         {"id":15,"user_id":2,"timestamp_seconds":20,"content":"outro","username":"sam"}]
        """#
        private let oneMarker = #"[{"id":30,"user_id":2,"timestamp_seconds":5,"content":"intro","username":"sam"}]"#

        private func track(_ id: String, _ anchor: SongCommentAnchor) -> NowPlayingTrack {
            NowPlayingTrack(id: id, title: id, subtitle: nil, artworkUrl: nil, audioUrl: url, commentAnchor: anchor)
        }

        @Test func tappingADotShowsItsCommentAndTappingAgainHidesIt() async {
            StubURLProtocol.stub("GET", "/song-comments/album/3", body: twoMarkers)
            let vm = SongCommentsViewModel()
            await vm.load(anchor: SongCommentAnchor(albumId: 3))

            vm.toggleMarker(15)
            #expect(vm.pinnedMarker?.content == "outro")
            vm.toggleMarker(12)
            #expect(vm.pinnedMarker?.content == "bass")
            vm.toggleMarker(12)
            #expect(vm.pinnedMarker == nil)
        }

        @Test func aNewTrackDropsTheOldPinSheetAndMarkers() async {
            StubURLProtocol.stub("GET", "/song-comments/album/3", body: twoMarkers)
            StubURLProtocol.stub("GET", "/song-comments/post/41", body: oneMarker)
            let vm = SongCommentsViewModel()
            let first = track("a", SongCommentAnchor(albumId: 3))
            await vm.trackChanged(to: first)
            vm.toggleMarker(12)
            vm.openComposer(for: first, at: 14)

            await vm.trackChanged(to: track("b", SongCommentAnchor(postId: 41)))

            #expect(vm.pinnedMarker == nil)
            #expect(vm.composer == nil)
            #expect(vm.markers.map(\.id) == [30])
        }

        @Test func aTrackWithNoAnchorHasNoMarkersAndMakesNoRequest() async {
            StubURLProtocol.stub("GET", "/song-comments/album/3", body: twoMarkers)
            let vm = SongCommentsViewModel()
            await vm.trackChanged(to: track("a", SongCommentAnchor(albumId: 3)))
            StubURLProtocol.reset()

            await vm.trackChanged(to: NowPlayingTrack(id: "x", title: "x", subtitle: nil, artworkUrl: nil, audioUrl: url))

            #expect(vm.markers.isEmpty)
            #expect(StubURLProtocol.calls.isEmpty)
        }

        @Test func aSlowReplyForTheLastTrackDoesNotOverwriteTheNewOne() async throws {
            StubURLProtocol.stub("GET", "/song-comments/album/3", body: twoMarkers, delay: 0.6)
            StubURLProtocol.stub("GET", "/song-comments/post/41", body: oneMarker)
            let vm = SongCommentsViewModel()

            let slow = Task { await vm.trackChanged(to: track("a", SongCommentAnchor(albumId: 3))) }
            try await Task.sleep(for: .milliseconds(100))
            await vm.trackChanged(to: track("b", SongCommentAnchor(postId: 41)))
            await slow.value

            #expect(vm.markers.map(\.id) == [30])
        }

        @Test func aPinIsDroppedWhenItsCommentIsGoneAfterAReload() async {
            StubURLProtocol.stub("GET", "/song-comments/album/3", body: twoMarkers)
            let vm = SongCommentsViewModel()
            await vm.load(anchor: SongCommentAnchor(albumId: 3))
            vm.toggleMarker(15)

            StubURLProtocol.stub("GET", "/song-comments/album/3", body: oneMarker)
            await vm.load(anchor: SongCommentAnchor(albumId: 3))

            #expect(vm.pinnedMarker == nil)
        }
    }

    /// Real playback through AVAudioEngine of a few seconds of silence served
    /// by the stub server. Slower than the rest (it runs in real time).
    @MainActor
    @Suite(.serialized)
    struct AudioPlayerSeekTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            for name in ["a", "b", "c"] {
                StubURLProtocol.stub("GET", "/audio/\(name).wav", data: silentWAV(seconds: 4), contentType: "audio/wav")
            }
        }

        private func track(_ name: String) -> NowPlayingTrack {
            NowPlayingTrack(id: name, title: name, subtitle: nil, artworkUrl: nil,
                            audioUrl: URL(string: "https://stub.test/api/audio/\(name).wav")!)
        }

        @Test func playingKnowsTheLengthAndMovesForward() async {
            let player = AudioPlayer()
            await player.play(track: track("a"))
            defer { Task { await player.stop() } }

            #expect(player.isPlaying)
            #expect(abs(player.duration - 4) < 0.01)
            #expect(await waitUntil { player.currentTime > 0.2 })
        }

        @Test func seekingWhilePlayingCountsFromTheNewSpot() async {
            let player = AudioPlayer()
            await player.play(track: track("a"))
            defer { Task { await player.stop() } }

            player.seek(to: 2.5)

            #expect(abs(player.currentTime - 2.5) < 0.01)
            #expect(player.isPlaying)
            // The node's clock restarts at 0 on a seek. Without the offset the
            // bar would jump back to the start.
            #expect(await waitUntil { player.currentTime > 2.7 })
            #expect(player.currentTime >= 2.5)
        }

        @Test func seekingWhilePausedStaysPausedThenResumesFromThere() async {
            let player = AudioPlayer()
            await player.play(track: track("a"))
            defer { Task { await player.stop() } }
            player.togglePlayPause()
            #expect(!player.isPlaying)

            player.seek(to: 1.5)

            #expect(!player.isPlaying)
            #expect(abs(player.currentTime - 1.5) < 0.01)
            try? await Task.sleep(for: .milliseconds(300))
            #expect(abs(player.currentTime - 1.5) < 0.01)

            player.togglePlayPause()
            #expect(await waitUntil { player.currentTime > 1.7 })
            #expect(player.currentTime >= 1.5)
        }

        @Test func seekingIsClampedToTheTrack() async {
            let player = AudioPlayer()
            await player.play(track: track("a"))
            defer { Task { await player.stop() } }
            player.togglePlayPause()

            player.seek(to: -5)
            #expect(player.currentTime == 0)
            player.seek(to: 99)
            #expect(player.currentTime <= player.duration)
            #expect(player.currentTime > player.duration - 0.01)
        }

        @Test func seekingDoesNotCountAsTheTrackEnding() async throws {
            let player = AudioPlayer()
            await player.play(queue: [track("a"), track("b")])
            defer { Task { await player.stop() } }

            // Each seek stops the old schedule, which fires its "finished"
            // handler. None of these may move the queue on.
            player.seek(to: 1)
            player.seek(to: 2)
            player.seek(to: 0.5)
            try await Task.sleep(for: .milliseconds(500))

            #expect(player.queueIndex == 0)
            #expect(player.currentTrack?.id == "a")
            #expect(player.isPlaying)
        }

        @Test func seekingToTheEndMovesOnExactlyOnce() async throws {
            let player = AudioPlayer()
            await player.play(queue: [track("a"), track("b"), track("c")])
            defer { Task { await player.stop() } }

            player.seek(to: player.duration - 0.2)

            #expect(await waitUntil { player.currentTrack?.id == "b" })
            try await Task.sleep(for: .milliseconds(700))
            #expect(player.currentTrack?.id == "b")
            #expect(player.queueIndex == 1)
        }

        @Test func stoppingResetsThePosition() async {
            let player = AudioPlayer()
            await player.play(track: track("a"))
            player.seek(to: 2)

            await player.stop()

            #expect(player.currentTime == 0)
            #expect(player.duration == 0)
            #expect(player.currentTrack == nil)
        }
    }
}
