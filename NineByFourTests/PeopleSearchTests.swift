import Foundation
import Testing
@testable import NineByFour

// Discover → People: iOS had no way to find other users.

struct PeopleSearchEndpointTests {
    @Test func matchesTheAPI() {
        #expect(APIEndpoint.searchUsers.path == "/users/search")
        #expect(APIEndpoint.searchUsers.method == .GET)
        #expect(APIEndpoint.searchUsers.requiresAuth)
        #expect(DiscoverSection.allCases.last == .people)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct PeopleSearchViewModelTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        private func lastQuery() -> String? {
            let url = StubURLProtocol.requests.last?.url
            return url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value }
        }

        @Test func searchesTheTrimmedNameAndKeepsTheResults() async {
            StubURLProtocol.stub("GET", "/users/search", body: #"[{"user_id":9,"username":"mojo"},{"user_id":12,"username":"mojo_fan"}]"#)
            let vm = PeopleSearchViewModel()
            vm.query = "  mo "

            await vm.search()

            #expect(lastQuery() == "mo")
            #expect(vm.results.map(\.username) == ["mojo", "mojo_fan"])
            #expect(vm.searchedQuery == "mo")
            #expect(vm.searchError == nil)
        }

        @Test func doesNotAskTheServerForOneLetter() async {
            let vm = PeopleSearchViewModel()
            vm.query = "m"

            await vm.search()

            #expect(StubURLProtocol.calls.isEmpty)
            #expect(vm.results.isEmpty)
            #expect(vm.searchedQuery == nil)
        }

        @Test func saysSoWhenTheSearchFails() async {
            StubURLProtocol.stub("GET", "/users/search", status: 500, body: #"{"message":"Search failed."}"#)
            let vm = PeopleSearchViewModel()
            vm.query = "mojo"

            await vm.search()

            #expect(vm.searchError == "Couldn't search right now. Try again.")
        }

        @Test func loadsSimilarTasteAndWhoYouAlreadyFollow() async {
            StubURLProtocol.stub("GET", "/profile/suggestions", body: #"[{"user_id":9,"username":"mojo","profile_image":null,"overlap_count":5}]"#)
            StubURLProtocol.stub("GET", "/users/1/following", body: #"[{"user_id":9,"username":"mojo"}]"#)
            let vm = PeopleSearchViewModel()

            await vm.loadStart(myUserId: 1)

            #expect(vm.suggestions.map(\.overlapCount) == [5])
            #expect(vm.isFollowing(9))
            #expect(!vm.isFollowing(12))
            vm.setFollowing(9, false)
            #expect(!vm.isFollowing(9))
        }

        @Test func aFailedStartLeavesEmptyLists() async {
            let vm = PeopleSearchViewModel()

            await vm.loadStart(myUserId: 1)

            #expect(vm.suggestions.isEmpty)
            #expect(vm.followingIds.isEmpty)
        }
    }
}
