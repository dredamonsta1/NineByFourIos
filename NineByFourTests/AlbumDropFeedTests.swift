import Foundation
import Testing
@testable import NineByFour

// Story 49: album drops in the feed, and the new releases strip above it.

/// GET /feed/public?include=album, trimmed (production, 2026-12-01), plus an
/// album drop row. No artist had dropped yet, so the album row's keys are
/// copied from the backend's DROP_ROW_COLUMNS (nineByFourApi albumDropFeed.ts).
private let publicFeedJSON = #"""
[
 {"id":7,"user_id":50,"content":null,"image_url":null,"caption":null,"video_url":null,"video_type":null,
  "post_type":"album","created_at":"2026-12-01T03:00:00.000Z","username":"averray","is_agent_post":false,
  "verified_count":0,"disputed_count":0,"profile_image":null,"album_id":7,"album_name":"Midnight Garden",
  "album_image_url":"https://img.test/cover.jpg","release_type":"ep","release_date":null,"year":2026,
  "price_cents":499,"artist_id":130467,"artist_name":"Aver Ray","artist_image_url":null},
 {"id":19996,"user_id":167,"content":"Mickey Factz Says He Wrote For Iggy Azalea","post_type":"text",
  "created_at":"2026-12-01T04:00:33.545Z","username":"9by4News","is_agent_post":true,
  "source_url":"https://allhiphop.com/news/x/","provenance_urls":null,"agent_id":null,
  "category":"entertainment","verified_count":0,"disputed_count":0}
]
"""#

/// GET /albums/new-releases, trimmed (production, 2026-12-01).
private let newReleasesJSON = #"""
[
 {"album_id":1065251,"album_name":"4 Seasons of Boyz II Men: Winter Without You",
  "album_image_url":"https://i.scdn.co/image/ab67616d00001e0281aab0ffd86646d68505c9d7",
  "release_type":"album","release_date":"2026-11-13T00:00:00.000Z","year":2026,"artist_id":624,
  "artist_name":"Boyz II Men","artist_image_url":"https://i.scdn.co/image/c8b0","on_stanbox":false,"dropped_at":null},
 {"album_id":1065252,"album_name":"The Rhythm & Soul of Christmas",
  "album_image_url":"https://i.scdn.co/image/ab67616d00001e021745effe0d4b399c56ef7b5f",
  "release_type":"album","release_date":"2026-11-13T00:00:00.000Z","year":2026,"artist_id":3836,
  "artist_name":"Brian McKnight","artist_image_url":null,"on_stanbox":false,"dropped_at":null}
]
"""#

@MainActor
struct AlbumDropDecodingTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    @Test func decodesAlbumDropsAlongsideOtherPosts() throws {
        let posts = try decode(LossyArray<FeedPost>.self, publicFeedJSON).elements
        #expect(posts.map(\.postType) == [.album, .text])
        let drop = posts[0]
        #expect(drop.albumName == "Midnight Garden")
        #expect(drop.artistId == 130467)
        #expect(drop.releaseType == "ep")
    }

    @Test func anUnknownPostTypeIsSkippedNotFatal() throws {
        // The bug this guards: one row of a type the app didn't know made the
        // whole [FeedPost] decode fail, and the feed showed nothing.
        let json = #"""
        [{"id":1,"user_id":2,"post_type":"text","created_at":"2026-12-01T00:00:00Z","content":"hi"},
         {"id":2,"user_id":2,"post_type":"hologram","created_at":"2026-12-01T00:00:00Z"},
         {"id":3,"user_id":2,"post_type":"image","created_at":"2026-12-01T00:00:00Z","image_url":"/x.jpg"}]
        """#
        let posts = try decode(LossyArray<FeedPost>.self, json).elements
        #expect(posts.map(\.id) == [1, 3])
    }

    @Test func decodesNewReleasesAndReadsOnlyTheDay() throws {
        let rows = try decode(LossyArray<NewRelease>.self, newReleasesJSON).elements
        #expect(rows.count == 2)
        #expect(rows[0].releaseDay == "2026-11-13")
        #expect(rows[0].onStanbox == false)
    }

    @Test func feedKeysDontCollideAcrossTypes() throws {
        let posts = try decode(LossyArray<FeedPost>.self, #"""
        [{"id":7,"user_id":1,"post_type":"text","created_at":"2026-12-01T00:00:00Z"},
         {"id":7,"user_id":1,"post_type":"image","created_at":"2026-12-01T00:00:00Z"}]
        """#).elements
        #expect(Set(posts.map(\.feedKey)).count == 2)
    }
}

@MainActor
struct NewReleaseDateTests {
    private let newYork: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    @Test func aReleaseDayStaysOnItsDayInUSTimeZones() throws {
        let rows = try JSONDecoder().decode(LossyArray<NewRelease>.self, from: Data(newReleasesJSON.utf8)).elements
        let shown = try #require(rows[0].shownDate(calendar: newYork))
        #expect(newYork.component(.day, from: shown) == 13)
    }

    @Test func aStanboxDropShowsWhenItDropped() throws {
        let drop = try JSONDecoder().decode(NewRelease.self, from: Data(#"""
        {"album_id":7,"album_name":"Midnight Garden","artist_id":130467,"artist_name":"Aver Ray",
         "release_type":"ep","release_date":null,"year":2026,"on_stanbox":true,"dropped_at":"2026-11-29T15:00:00.000Z"}
        """#.utf8))
        let shown = try #require(drop.shownDate(calendar: newYork))
        #expect(newYork.component(.day, from: shown) == 29)
        #expect(drop.year == 2026)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct FeedLoadingTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            // A token is present, so the public-feed test also proves no
            // token is attached to public requests.
            KeychainHelper.shared.saveToken("test-token")
        }

        private func query(of path: String) -> [URLQueryItem] {
            let request = StubURLProtocol.requests.last { $0.url?.path == "/api\(path)" }
            guard let url = request?.url else { return [] }
            return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        }

        @Test func signedOutLoadsThePublicFeedWithAlbumsAndTheReleasesStrip() async throws {
            StubURLProtocol.stub("GET", "/feed/public", body: publicFeedJSON)
            StubURLProtocol.stub("GET", "/albums/new-releases", body: newReleasesJSON)
            let vm = FeedViewModel()

            await vm.loadFeed(signedIn: false)

            #expect(StubURLProtocol.calls.contains("GET /feed/public"))
            #expect(!StubURLProtocol.calls.contains("GET /feed"))
            #expect(query(of: "/feed/public").contains(URLQueryItem(name: "include", value: "album")))
            // No token on public requests.
            let publicRequest = StubURLProtocol.requests.first { $0.url?.path == "/api/feed/public" }
            #expect(publicRequest?.value(forHTTPHeaderField: "Authorization") == nil)
            // Releases go to the strip, not into the posts.
            #expect(vm.newReleases.map(\.albumId) == [1065251, 1065252])
            #expect(vm.posts.map(\.postType) == [.album, .text])
            #expect(vm.errorMessage == nil)
        }

        @Test func aFailedNewReleasesCallStillShowsTheFeed() async throws {
            StubURLProtocol.stub("GET", "/feed/public", body: publicFeedJSON)
            StubURLProtocol.stub("GET", "/albums/new-releases", status: 500, body: #"{"message":"down"}"#)
            let vm = FeedViewModel()

            await vm.loadFeed(signedIn: false)

            #expect(vm.posts.count == 2)
            #expect(vm.newReleases.isEmpty)
            #expect(vm.errorMessage == nil)
        }

        @Test func deletingAPostLeavesOtherTypesWithTheSameId() async throws {
            StubURLProtocol.stub("DELETE", "/feed/text/7")
            let vm = FeedViewModel()
            vm.posts = [
                FeedPost(id: 7, userId: 1, postType: .text, createdAt: "2026-12-01T00:00:00Z"),
                FeedPost(id: 7, userId: 0, postType: .album, createdAt: "2026-12-01T00:00:00Z"),
            ]

            await vm.deletePost(type: "text", id: 7)

            #expect(vm.posts.map(\.feedKey) == ["album-7"])
        }
    }
}
