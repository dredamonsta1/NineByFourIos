import Foundation
import Testing
@testable import NineByFour

// The artist page's "Fans also love" strip: Top 20 co-listing first, with
// similar-sound artists filling in when too few fans overlap (as on the web).
extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct SimilarArtistsTests {
        // Trimmed from the live API shapes, 2026-12-31.
        private static func related(_ ids: [Int]) -> String {
            "[" + ids.map { #"{"artist_id":\#($0),"artist_name":"Fan\#($0)","image_url":"https://i.scdn.co/image/\#($0).jpg","genre":"Hip Hop / Gospel","overlap_count":4}"# }
                .joined(separator: ",") + "]"
        }
        private static let similar = #"[{"artist_id":3,"artist_name":"Fan3","image_url":null,"genre":"Pop","score":9.1,"reasons":{"shared_tags":["hip-hop"],"co_list":1}},{"artist_id":18874,"artist_name":"3-2","image_url":"https://i.scdn.co/image/a.jpg","genre":"dirty south","score":8.3,"reasons":{"shared_tags":["southern-hip-hop","hardcore-hip-hop","hip-hop"],"co_list":0}}]"#

        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        @Test func enoughFanOverlapShowsFansAlsoLoveWithoutAskingForSimilar() async {
            StubURLProtocol.stub("GET", "/artists/1/related", body: Self.related([2, 3, 4, 5]))
            let vm = SimilarArtistsViewModel()

            await vm.load(artistId: 1)

            #expect(StubURLProtocol.calls == ["GET /artists/1/related"])
            #expect(vm.title == "Fans also love")
            #expect(vm.artists.map(\.artistId) == [2, 3, 4, 5])
            #expect(SimilarArtistsViewModel.reason(for: vm.artists[0]) == "Hip Hop")
        }

        @Test func fewFansAreTopUpWithSimilarSoundingArtists() async {
            StubURLProtocol.stub("GET", "/artists/1/related", body: Self.related([3]))
            StubURLProtocol.stub("GET", "/artists/1/similar", body: Self.similar)
            let vm = SimilarArtistsViewModel()

            await vm.load(artistId: 1)

            #expect(StubURLProtocol.calls == ["GET /artists/1/related", "GET /artists/1/similar"])
            #expect(vm.title == "Similar artists")
            // Fan3 is in both lists; it's shown once, as a fan pick.
            #expect(vm.artists.map(\.artistId) == [3, 18874])
            #expect(SimilarArtistsViewModel.reason(for: vm.artists[1]) == "southern hip-hop · hardcore hip-hop")
        }

        @Test func nothingToShowWhenBothFail() async {
            StubURLProtocol.stub("GET", "/artists/1/related", status: 500, body: #"{"message":"x"}"#)
            StubURLProtocol.stub("GET", "/artists/1/similar", status: 500, body: #"{"message":"x"}"#)
            let vm = SimilarArtistsViewModel()

            await vm.load(artistId: 1)

            #expect(vm.artists.isEmpty)
        }
    }
}

@Suite struct SimilarArtistsCombineTests {
    private func artist(_ id: Int) -> SimilarArtist { SimilarArtist(artistId: id, artistName: "A\(id)") }

    @Test func neverShowsThePagesOwnArtistAndStopsAtEight() {
        let result = SimilarArtistsViewModel.combine(
            fans: [artist(1), artist(2)], similar: (3...12).map(artist), excluding: 1
        )
        #expect(result.artists.map(\.artistId) == [2, 3, 4, 5, 6, 7, 8, 9])
        #expect(result.title == "Similar artists")
    }

    @Test func tagLabelsReadLikeTheWeb() {
        #expect(SimilarArtistsViewModel.tagLabel("r-and-b") == "R&B")
        #expect(SimilarArtistsViewModel.tagLabel("edm") == "EDM")
        #expect(SimilarArtistsViewModel.tagLabel("uk-garage") == "UK garage")
        #expect(SimilarArtistsViewModel.tagLabel("dream-pop") == "dream pop")
    }

    @Test func theEndpointsArePublic() {
        #expect(APIEndpoint.relatedArtists(id: 7).path == "/artists/7/related")
        #expect(APIEndpoint.similarArtists(id: 7).path == "/artists/7/similar")
        #expect(!APIEndpoint.relatedArtists(id: 7).requiresAuth)
        #expect(!APIEndpoint.similarArtists(id: 7).requiresAuth)
    }
}
