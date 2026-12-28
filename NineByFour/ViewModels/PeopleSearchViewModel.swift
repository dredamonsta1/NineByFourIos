import Foundation

/// Discover → People: find other users by username, and people with
/// similar taste before you type. iOS had no user search at all; the web has
/// it on your profile.
@MainActor
@Observable
final class PeopleSearchViewModel {
    /// The API ignores shorter searches.
    static let minQueryLength = 2

    var query = ""
    private(set) var results: [FollowUser] = []
    private(set) var suggestions: [TasteSuggestion] = []
    /// Who you already follow, so each Follow button starts right.
    private(set) var followingIds: Set<Int> = []
    private(set) var isSearching = false
    private(set) var searchError: String?
    /// The query the current results are for, so "No one found" only shows
    /// once a search for what's typed has come back.
    private(set) var searchedQuery: String?

    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isQueryLongEnough: Bool { trimmedQuery.count >= Self.minQueryLength }

    /// Suggestions and your following list. Failures leave them empty.
    func loadStart(myUserId: Int?) async {
        async let s: [TasteSuggestion]? = try? APIClient.shared.request(endpoint: .profileSuggestions)
        if let myUserId {
            let following: [FollowUser]? = try? await APIClient.shared.request(endpoint: .following(userId: myUserId))
            followingIds = Set((following ?? []).map(\.userId))
        }
        suggestions = await s ?? []
    }

    /// Runs the search for what's typed now. Call after a short pause in typing.
    func search() async {
        let q = trimmedQuery
        guard q.count >= Self.minQueryLength else {
            results = []
            searchedQuery = nil
            searchError = nil
            return
        }
        isSearching = true
        searchError = nil
        defer { isSearching = false }
        do {
            let found: [FollowUser] = try await APIClient.shared.request(
                endpoint: .searchUsers,
                queryItems: [URLQueryItem(name: "q", value: q)]
            )
            // A slower, older search mustn't overwrite a newer one.
            guard q == trimmedQuery else { return }
            results = found
            searchedQuery = q
        } catch {
            guard q == trimmedQuery else { return }
            searchError = "Couldn't search right now. Try again."
        }
    }

    func isFollowing(_ userId: Int) -> Bool { followingIds.contains(userId) }

    func setFollowing(_ userId: Int, _ on: Bool) {
        if on { followingIds.insert(userId) } else { followingIds.remove(userId) }
    }
}
