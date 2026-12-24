import Foundation
import Testing
@testable import NineByFour

// Story 13: the Recently added strip on Home, loaded end to end through
// APIClient against the stub server.
extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct RecentlyAddedTests {
        // Trimmed from the live API shape (GET /artists/recent), 2026-12-24.
        private static let body = #"[{"artist_id":130490,"artist_name":"GawdHunter","image_url":"https://i.scdn.co/image/a.jpg","genre":null,"state":null,"country":null,"region":null,"count":0},{"artist_id":130474,"artist_name":"Dennis Brown","image_url":"https://i.scdn.co/image/b.jpg","genre":"Reggae","state":null,"country":"Jamaica","region":null,"count":0}]"#

        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        @Test func loadsTheNewestArtistsInOrder() async {
            StubURLProtocol.stub("GET", "/artists/recent", body: Self.body)
            let vm = ArtistListViewModel()

            await vm.loadRecent()

            #expect(StubURLProtocol.calls == ["GET /artists/recent"])
            #expect(vm.recent.map(\.artistName) == ["GawdHunter", "Dennis Brown"])
            #expect(vm.recent.last?.place == "Jamaica")
        }

        @Test func aFailedRequestLeavesTheStripHidden() async {
            StubURLProtocol.stub("GET", "/artists/recent", status: 500, body: #"{"message":"Failed"}"#)
            let vm = ArtistListViewModel()

            await vm.loadRecent()

            #expect(vm.recent.isEmpty)
        }
    }
}
