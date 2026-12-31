import Foundation
import Observation

// App-level navigation state. Owns which bottom tab is selected so
// non-tab views (like the album Buy button in ArtistDetailSheet) can
// programmatically switch tabs — e.g. tapping "Owned" on a bought
// album routes into the Library tab.
@Observable
final class Router {
    enum Tab: Int, Hashable {
        case home
        case feed
        case discover
        case messages
        case library
        case profile
    }

    var selectedTab: Tab = .home

    /// Set when a tapped push should open the notifications screen. The Feed
    /// tab opens it and clears this, including on a cold start.
    var notificationsRequested = false

    /// Set when a tapped group-message push should open that group. The
    /// Messages tab opens it and clears this.
    var pendingGroupId: Int?

    /// A tapped message push: the Messages tab, and the group if it's one.
    @MainActor
    func openMessages(groupId: Int?) {
        selectedTab = .messages
        pendingGroupId = groupId
    }

    @MainActor
    func openNotifications() {
        selectedTab = .feed
        notificationsRequested = true
    }

    @MainActor
    func openLibrary() {
        selectedTab = .library
    }
}
