import Foundation
import Testing
@testable import NineByFour

// Story 49: album drops and new releases in the feed.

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
struct FeedMergeTests {
    private let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    private func post(_ id: Int, _ iso: String, type: PostType = .text, fan: Bool? = nil, albumId: Int? = nil) -> FeedPost {
        var p = FeedPost(id: id, userId: 1, postType: type, createdAt: iso)
        p.isFanDrop = fan
        p.albumId = albumId
        return p
    }

    private func release(_ albumId: Int, _ day: String, onStanbox: Bool = false) throws -> NewRelease {
        try JSONDecoder().decode(NewRelease.self, from: Data(#"""
        {"album_id":\#(albumId),"album_name":"Album \#(albumId)","artist_id":3,"artist_name":"Kanye West",
         "release_type":"album","release_date":"\#(day)T00:00:00.000Z","on_stanbox":\#(onStanbox)}
        """#.utf8))
    }

    private func keys(_ feed: [FeedPost]) -> [String] { feed.map(\.feedKey) }

    @Test func goesInByReleaseDayWithoutResortingTheFeed() throws {
        let feed = [post(1, "2026-11-30T17:00:00Z"), post(2, "2026-11-25T17:00:00Z")]
        let out = FeedMerge.mergeReleases(into: feed, releases: [try release(10, "2026-11-27")], calendar: utc)
        #expect(keys(out) == ["text-1", "release-10", "text-2"])
    }

    @Test func keepsAFansPinnedDropsOnTop() throws {
        let pinned = post(7, "2026-11-20T17:00:00Z", type: .album, fan: true, albumId: 7)
        let out = FeedMerge.mergeReleases(
            into: [pinned, post(1, "2026-11-28T17:00:00Z")],
            releases: [try release(10, "2026-11-29")],
            calendar: utc
        )
        #expect(keys(out) == ["album-7", "release-10", "text-1"])
    }

    @Test func leavesOutStanboxDropsAlreadyInTheFeed() throws {
        let drop = post(7, "2026-11-29T17:00:00Z", type: .album, albumId: 7)
        let out = FeedMerge.mergeReleases(
            into: [drop],
            releases: [try release(7, "2026-11-29", onStanbox: true), try release(8, "2026-11-29")],
            calendar: utc
        )
        #expect(keys(out).filter { $0.hasPrefix("release") } == ["release-8"])
    }

    @Test func addsAtMostFifteenKeepingTheAPIsOrder() throws {
        let many = try (0..<40).map { try release(100 + $0, "2026-11-20") }
        let out = FeedMerge.mergeReleases(into: [], releases: many, calendar: utc)
        #expect(out.count == FeedMerge.maxReleases)
        #expect(out.first?.albumId == 100)
    }

    @Test func returnsTheFeedUnchangedWithNoReleases() {
        let feed = [post(1, "2026-11-30T17:00:00Z")]
        #expect(keys(FeedMerge.mergeReleases(into: feed, releases: [], calendar: utc)) == ["text-1"])
    }

    @Test func aReleaseDayStaysOnItsDayInUSTimeZones() throws {
        let noon = try #require(FeedMerge.noon(of: "2026-11-13", calendar: utc))
        #expect(utc.component(.day, from: noon) == 13)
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

        @Test func signedOutLoadsThePublicFeedWithAlbumsAndReleases() async throws {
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
            let types: [PostType] = vm.posts.map(\.postType)
            let releaseCount = types.filter { $0 == PostType.release }.count
            #expect(releaseCount == 2)
            #expect(types.contains(PostType.album))
            #expect(vm.errorMessage == nil)
        }

        @Test func aFailedNewReleasesCallStillShowsTheFeed() async throws {
            StubURLProtocol.stub("GET", "/feed/public", body: publicFeedJSON)
            StubURLProtocol.stub("GET", "/albums/new-releases", status: 500, body: #"{"message":"down"}"#)
            let vm = FeedViewModel()

            await vm.loadFeed(signedIn: false)

            #expect(vm.posts.count == 2)
            #expect(vm.errorMessage == nil)
        }

        @Test func deletingAPostLeavesOtherTypesWithTheSameId() async throws {
            StubURLProtocol.stub("DELETE", "/feed/text/7")
            let vm = FeedViewModel()
            vm.posts = [
                FeedPost(id: 7, userId: 1, postType: .text, createdAt: "2026-12-01T00:00:00Z"),
                FeedPost(id: 7, userId: 0, postType: .release, createdAt: "2026-12-01T00:00:00Z"),
            ]

            await vm.deletePost(type: "text", id: 7)

            #expect(vm.posts.map(\.feedKey) == ["release-7"])
        }
    }
}
