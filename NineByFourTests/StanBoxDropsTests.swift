import Foundation
import Testing
@testable import NineByFour

// The billboard at the top of Home: artists' own StanBox releases only,
// loaded through APIClient against the stub server.
extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct StanBoxDropsTests {
        // GET /albums/new-releases shape: drops first, then catalog fill.
        private static let body = #"[{"album_id":7,"album_name":"Midnight Garden","album_image_url":"https://res.cloudinary.com/x/a.jpg","release_type":"ep","release_date":null,"year":2026,"artist_id":130467,"artist_name":"Aver Ray","artist_image_url":null,"on_stanbox":true,"dropped_at":"2026-12-29T15:00:00.000Z"},{"album_id":8,"album_name":"Night Drive","album_image_url":null,"release_type":"album","release_date":null,"year":2026,"artist_id":130470,"artist_name":"Mojo","artist_image_url":null,"on_stanbox":true,"dropped_at":"2026-12-20T15:00:00.000Z"},{"album_id":2001,"album_name":"A Morning Walk","album_image_url":"https://i.scdn.co/image/b.jpg","release_type":"album","release_date":"2026-12-19T00:00:00.000Z","year":2026,"artist_id":55,"artist_name":"Larry June","artist_image_url":null,"on_stanbox":false,"dropped_at":null}]"#

        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        @Test func keepsOnlyStanBoxDropsNewestFirst() async {
            StubURLProtocol.stub("GET", "/albums/new-releases", body: Self.body)
            let vm = ArtistListViewModel()

            await vm.loadDrops()

            #expect(StubURLProtocol.calls == ["GET /albums/new-releases"])
            #expect(vm.drops.map(\.albumId) == [7, 8])
        }

        @Test func onlyCatalogReleasesLeavesItHidden() async {
            StubURLProtocol.stub("GET", "/albums/new-releases",
                                 body: #"[{"album_id":2001,"album_name":"A Morning Walk","artist_id":55,"artist_name":"Larry June","on_stanbox":false}]"#)
            let vm = ArtistListViewModel()

            await vm.loadDrops()

            #expect(vm.drops.isEmpty)
        }

        @Test func aFailedRequestLeavesItHidden() async {
            StubURLProtocol.stub("GET", "/albums/new-releases", status: 500, body: #"{"message":"Failed"}"#)
            let vm = ArtistListViewModel()

            await vm.loadDrops()

            #expect(vm.drops.isEmpty)
        }
    }
}

struct StanBoxDropsPagingTests {
    @Test func advancesAndWrapsAround() {
        #expect(StanBoxDropsBillboard.nextPage(after: 0, count: 3) == 1)
        #expect(StanBoxDropsBillboard.nextPage(after: 2, count: 3) == 0)
        #expect(StanBoxDropsBillboard.nextPage(after: 0, count: 0) == 0)
    }

    @Test func aReleaseRowBecomesAPlayableAlbum() {
        let album = Album(albumId: 7, artistId: 130467, albumName: "Midnight Garden", albumImageUrl: nil)
        #expect(album.albumId == 7)
        #expect(album.year == nil)
        #expect(!album.isOnSale)
    }
}
