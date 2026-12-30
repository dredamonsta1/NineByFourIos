import Foundation
import Testing
@testable import NineByFour

// Story 50: #bars lyric annotations.

/// Two rows of GET /feed?include=album from the Story 50 backend (nineByFourApi
/// #174) running against a seeded local database, 2026-12-01: an annotation's
/// post and a plain text post. Production had no annotations yet.
private let feedJSON = #"""
[
 {"id":6,"user_id":6,"content":"#bars “Last stop, last stop, nobody gets off” — The hook flips it: everyone else gets off, they stay on.",
  "post_type":"text","created_at":"2026-12-01T21:57:24.349Z","username":"quietstorm","is_agent_post":false,
  "verified_count":0,"disputed_count":0,"lyric_annotation_id":6,"lyric_track_id":1,
  "lyric_line_text":"Last stop, last stop, nobody gets off",
  "lyric_body":"The hook flips it: everyone else gets off, they stay on.","lyric_track_title":"Last Stop",
  "lyric_album_id":1,"lyric_album_image_url":null,"lyric_artist_id":1,"lyric_artist_name":"Juno Vale",
  "lyric_is_artist":false,"lyric_vote_count":0,"lyric_voted":false,"follower_count":0},
 {"id":11,"user_id":1,"content":"Wu-Tang Clan To Be Inducted Into Rock & Roll Hall of Fame","post_type":"text",
  "created_at":"2026-12-01T21:57:38.072Z","username":"9by4News","lyric_annotation_id":null,
  "lyric_is_artist":null,"lyric_vote_count":null}
]
"""#

/// GET /lyrics/tracks/:id, in the shape routes/lyrics.ts builds (track fields,
/// lines, annotations, detached).
private let lyricsPageJSON = #"""
{"track_id":1,"title":"Last Stop","position":1,"lyrics_updated_at":"2026-12-01T21:57:20.000Z","has_audio":false,
 "album_id":1,"album_name":"Night Bus Notebook","album_image_url":null,"artist_id":1,"artist_name":"Juno Vale",
 "lines":["Window fogged up, I'm writing my name in it","","Rode the 42 till the driver knew my face"],
 "annotations":[
  {"id":2,"track_id":1,"user_id":1,"post_id":2,"line_index":2,"line_text":"Rode the 42 till the driver knew my face",
   "body":"The 42 ran past midnight.","created_at":"2026-12-01T21:57:21.000Z","username":"junovale","profile_image":null,
   "is_artist":true,"vote_count":1,"voted":false,"track_title":"Last Stop","album_id":1,"album_name":"Night Bus Notebook",
   "album_image_url":null,"artist_id":1,"artist_name":"Juno Vale"},
  {"id":1,"track_id":1,"user_id":2,"post_id":1,"line_index":2,"line_text":"Rode the 42 till the driver knew my face",
   "body":"The bus route as a timeline.","created_at":"2026-12-01T21:57:20.000Z","username":"linernotes","profile_image":null,
   "is_artist":false,"vote_count":2,"voted":true}
 ],
 "detached":[
  {"id":9,"track_id":1,"user_id":3,"post_id":9,"line_index":null,"line_text":"A line that was cut","body":"Gone now.",
   "created_at":"2026-12-01T21:57:22.000Z","username":"quietstorm","is_artist":false,"vote_count":0,"voted":false}
 ]}
"""#

private let songsJSON = #"""
[{"track_id":1,"title":"Last Stop","position":1,"album_id":1,"album_name":"Night Bus Notebook","album_image_url":null,
  "artist_id":1,"artist_name":"Juno Vale","annotation_count":6}]
"""#

@MainActor
struct LyricAnnotationDecodingTests {
    @Test func feedAnnotationPostCarriesItsCard() throws {
        let posts = try JSONDecoder().decode(LossyArray<FeedPost>.self, from: Data(feedJSON.utf8)).elements
        #expect(posts.count == 2)
        let card = try #require(posts[0].lyricAnnotation)
        #expect(card.id == 6)
        #expect(card.trackId == 1)
        #expect(card.lineText == "Last stop, last stop, nobody gets off")
        #expect(card.trackTitle == "Last Stop")
        #expect(card.artistName == "Juno Vale")
        #expect(card.userId == 6)
        #expect(card.isArtist == false)
        #expect(posts[1].lyricAnnotation == nil)
        #expect(posts[1].postType == .text)
    }

    @Test func lyricsPageGroupsNotesByLine() throws {
        let page = try JSONDecoder().decode(LyricsPage.self, from: Data(lyricsPageJSON.utf8))
        #expect(page.lines.count == 3)
        #expect(page.notes(onLine: 2).map(\.id) == [2, 1])
        #expect(page.notes(onLine: 0).isEmpty)
        #expect(page.detached.first?.lineIndex == nil)
        #expect(page.detached.first?.lineText == "A line that was cut")
    }

    @Test func songsDecode() throws {
        let songs = try JSONDecoder().decode(LossyArray<LyricSong>.self, from: Data(songsJSON.utf8)).elements
        #expect(songs.first?.trackId == 1)
        #expect(songs.first?.annotationCount == 6)
    }
}

struct BarsQuoteTests {
    @Test func blankLinesAreVerseBreaks() {
        #expect(Bars.isAnnotatable("a bar"))
        #expect(!Bars.isAnnotatable("   "))
    }

    @Test func aTypedQuoteIsTwoLinesAnd150CharactersAtMost() {
        #expect(Bars.quoteProblem("one line") == nil)
        #expect(Bars.quoteProblem("one\n\ntwo") == nil)
        #expect(Bars.quoteProblem("   ") == "Type the line you're breaking down.")
        #expect(Bars.quoteProblem("a\nb\nc") == "Quote at most 2 lines.")
        #expect(Bars.quoteProblem(String(repeating: "x", count: 151)) == "Quote at most 150 characters.")
        #expect(Bars.quoteProblem(String(repeating: "x", count: 150)) == nil)
    }
}

@MainActor
struct TextComposerRulesTests {
    @Test func aTextPostNeedsOnlyText() {
        let vm = FeedViewModel()
        #expect(!vm.canPostText)
        vm.newPostContent = "#bars hello"
        #expect(vm.canPostText)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct LyricsRequestTests {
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

        @Test func aTextPostWithTheTagIsJustAText() async {
            StubURLProtocol.stub("POST", "/feed/text", status: 201, body: #"{"id":9,"user_id":5,"post_type":"text","created_at":"2026-12-30T00:00:00Z"}"#)
            StubURLProtocol.stub("GET", "/feed", body: "[]")
            StubURLProtocol.stub("GET", "/albums/new-releases", body: "[]")
            let vm = FeedViewModel()
            vm.newPostContent = "#bars hello"

            let ok = await vm.createTextPost()

            #expect(ok)
            #expect(StubURLProtocol.calls.contains("POST /feed/text"))
            #expect(!StubURLProtocol.calls.contains { $0.contains("/lyrics/") })
        }

        @Test func aTypedBreakdownSendsTheLineTextAndNoLineIndex() async throws {
            StubURLProtocol.stub("POST", "/lyrics/tracks/1/annotations", status: 201, body: #"""
            {"id":7,"line_text":"Rode the 42","body":"a diary","prompt_id":4}
            """#)

            let saved = try await LyricsAPI.postBreakdown(
                trackId: 1, body: BreakdownBody(lineText: "Rode the 42", body: "a diary", promptId: 4)
            )

            #expect(saved.promptId == 4)
            let json = try sentJSON("/lyrics/tracks/1/annotations")
            #expect(json["line_text"] as? String == "Rode the 42")
            #expect(json["prompt_id"] as? Int == 4)
            #expect(json["line_index"] == nil)
        }

        @Test func aTappedBreakdownSendsOnlyTheLineIndex() async throws {
            StubURLProtocol.stub("POST", "/lyrics/tracks/1/annotations", status: 201, body: #"{"id":8,"line_text":"x","body":"y"}"#)

            try await LyricsAPI.postBreakdown(trackId: 1, body: BreakdownBody(lineIndex: 2, body: "y"))

            let json = try sentJSON("/lyrics/tracks/1/annotations")
            #expect(json["line_index"] as? Int == 2)
            #expect(json["line_text"] == nil)
            #expect(json["prompt_id"] == nil)
        }

        @Test func anArtistsSongsAreAskedForByArtistId() async throws {
            StubURLProtocol.stub("GET", "/lyrics/songs", body: #"""
            [{"track_id":5,"title":"Opening Song","has_lyrics":false},{"track_id":6,"title":"Hook","has_lyrics":true}]
            """#)

            let songs = try await LyricsAPI.songs(artistId: 12, matching: " open ")

            #expect(songs.map(\.tapsLine) == [false, true])
            let url = try #require(StubURLProtocol.requests.last?.url)
            #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == [
                URLQueryItem(name: "artist_id", value: "12"), URLQueryItem(name: "q", value: "open"),
            ])
        }

        @Test func votingUsesPostAndUnvotingDelete() async throws {
            StubURLProtocol.stub("POST", "/lyrics/annotations/3/vote", body: #"{"id":3,"voted":true,"vote_count":5}"#)
            StubURLProtocol.stub("DELETE", "/lyrics/annotations/3/vote", body: #"{"id":3,"voted":false,"vote_count":4}"#)

            let on = try await LyricsAPI.setVote(annotationId: 3, voted: true)
            let off = try await LyricsAPI.setVote(annotationId: 3, voted: false)

            #expect(on.voted && on.voteCount == 5)
            #expect(!off.voted && off.voteCount == 4)
            #expect(StubURLProtocol.calls == ["POST /lyrics/annotations/3/vote", "DELETE /lyrics/annotations/3/vote"])
        }

        @Test func lyricsPageSendsTheTokenWhenSignedIn() async {
            StubURLProtocol.stub("GET", "/lyrics/tracks/1", body: lyricsPageJSON)
            let vm = LyricsViewModel()

            await vm.load(trackId: 1)

            #expect(vm.page?.title == "Last Stop")
            let request = StubURLProtocol.requests.last
            #expect(request?.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        }

        @Test func aMissingSongSaysSo() async {
            StubURLProtocol.stub("GET", "/lyrics/tracks/99", status: 404, body: #"{"message":"Song not found."}"#)
            let vm = LyricsViewModel()

            await vm.load(trackId: 99)

            #expect(vm.page == nil)
            #expect(vm.errorMessage == "Song not found.")
        }

        @Test func songSearchSendsTheQuery() async throws {
            StubURLProtocol.stub("GET", "/lyrics/songs", body: songsJSON)

            let songs = try await LyricsAPI.songs(matching: " juno ")

            #expect(songs.count == 1)
            let url = try #require(StubURLProtocol.requests.last?.url)
            #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == [URLQueryItem(name: "q", value: "juno")])
        }

        private func readAll(_ stream: InputStream) -> Data {
            stream.open(); defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            return data
        }
    }
}
