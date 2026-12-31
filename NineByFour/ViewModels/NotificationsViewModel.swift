import Foundation
import Observation

/// The bell's state: the unread count (checked every minute while the Feed
/// tab is on screen and the app is active) and the list. Opening the list
/// marks everything read; what was new stays highlighted until it reloads.
@Observable
final class NotificationsViewModel {
    static let pollSeconds: Double = 60

    /// Also the app icon badge, so the two never disagree.
    var unreadCount = 0 {
        didSet { if unreadCount != oldValue { setBadge(unreadCount) } }
    }
    var items: [AppNotification] = []
    var nextBefore: Int?
    var isLoading = false
    var isLoadingMore = false
    var errorMessage: String?

    private let fetchPage: @MainActor (Int?) async throws -> NotificationsPage
    private let fetchUnread: @MainActor () async throws -> Int
    private let markAll: @MainActor () async throws -> Int
    private let setBadge: @MainActor (Int) -> Void

    init(
        fetchPage: @escaping @MainActor (Int?) async throws -> NotificationsPage = { before in
            try await APIClient.shared.request(
                endpoint: .notifications,
                queryItems: before.map { [URLQueryItem(name: "before", value: String($0))] }
            )
        },
        fetchUnread: @escaping @MainActor () async throws -> Int = {
            let r: NotificationsUnread = try await APIClient.shared.request(endpoint: .notificationsUnreadCount)
            return r.unreadCount
        },
        markAll: @escaping @MainActor () async throws -> Int = {
            let r: NotificationsUnread = try await APIClient.shared.request(
                endpoint: .markNotificationsRead, body: MarkAllNotificationsRead()
            )
            return r.unreadCount
        },
        setBadge: @escaping @MainActor (Int) -> Void = { PushManager.setBadge($0) }
    ) {
        self.fetchPage = fetchPage
        self.fetchUnread = fetchUnread
        self.markAll = markAll
        self.setBadge = setBadge
    }

    /// A failed check leaves the badge as it was.
    @MainActor
    func refreshUnread() async {
        if let n = try? await fetchUnread() { unreadCount = n }
    }

    @MainActor
    func load() async {
        isLoading = items.isEmpty
        errorMessage = nil
        do {
            let page = try await fetchPage(nil)
            items = page.notifications
            nextBefore = page.nextBefore
            unreadCount = page.unreadCount
            if page.unreadCount > 0, let left = try? await markAll() {
                unreadCount = left
            }
        } catch {
            if items.isEmpty { errorMessage = "Couldn't load notifications." }
        }
        isLoading = false
    }

    @MainActor
    func loadMore() async {
        guard let before = nextBefore, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        if let page = try? await fetchPage(before) {
            let seen = Set(items.map(\.id))
            items += page.notifications.filter { !seen.contains($0.id) }
            nextBefore = page.nextBefore
        }
    }

    /// Signed out: nothing to show.
    @MainActor
    func reset() {
        unreadCount = 0
        items = []
        nextBefore = nil
        errorMessage = nil
    }

    var badge: String? {
        unreadCount <= 0 ? nil : unreadCount > 99 ? "99+" : String(unreadCount)
    }
}
