import Foundation
import Testing
@testable import NineByFour

// Notifications (nineByFourApi #214). JSON is the API's, from the local run
// on 2026-12-30.

private let pageJSON = #"""
{"notifications":[
 {"id":3,"kind":"comment","created_at":"2026-12-31T00:10:18.292Z","read_at":null,"post_type":"text","post_id":19,
  "comment_id":1,"prompt_id":null,"actor_id":5,"actor_username":"fantwo","actor_image":null,
  "comment_preview":"this is hard","prompt_title":null},
 {"id":2,"kind":"follow","created_at":"2026-12-31T00:10:18.244Z","read_at":"2026-12-31T00:12:00.000Z","post_type":null,
  "post_id":null,"comment_id":null,"prompt_id":null,"actor_id":5,"actor_username":"fantwo","actor_image":null,
  "comment_preview":null,"prompt_title":null},
 {"id":1,"kind":"bar_win","created_at":"2026-12-31T00:09:00.000Z","read_at":null,"post_type":"text","post_id":700,
  "comment_id":null,"prompt_id":4,"actor_id":null,"actor_username":null,"actor_image":null,
  "comment_preview":null,"prompt_title":"Best opener"},
 {"id":0,"kind":"brand_new_kind","created_at":"2026-12-31T00:08:00.000Z","read_at":null}
],"unread_count":3,"next_before":null}
"""#

private func page(_ json: String = pageJSON) throws -> NotificationsPage {
    try JSONDecoder().decode(NotificationsPage.self, from: Data(json.utf8))
}

struct NotificationDecodingTests {
    @Test func decodesEachKind() throws {
        let p = try page()
        #expect(p.unreadCount == 3)
        #expect(p.nextBefore == nil)
        let (comment, follow, win, unknown) = (p.notifications[0], p.notifications[1], p.notifications[2], p.notifications[3])

        #expect(comment.text == "@fantwo commented on your post")
        #expect(comment.quote == "this is hard")
        #expect(comment.destination == .myProfile)
        #expect(comment.isUnread)

        #expect(follow.text == "@fantwo followed you")
        #expect(follow.quote == nil)
        #expect(follow.destination == .profile(userId: 5))
        #expect(!follow.isUnread)

        #expect(win.text == "Your breakdown won Bar of the week")
        #expect(win.quote == "Best opener")
        #expect(win.destination == .prompt(id: 4))

        // A kind the app doesn't know yet doesn't break the list.
        #expect(unknown.kind == .unknown)
        #expect(unknown.text == "New activity")
        #expect(unknown.destination == .none)
    }

    @Test func shortTimes() {
        let now = FeedActivities.parseDate("2026-12-30T12:00:00Z")!
        #expect(AppNotification.shortAgo("2026-12-30T11:59:40Z", now: now) == "now")
        #expect(AppNotification.shortAgo("2026-12-30T11:55:00Z", now: now) == "5m")
        #expect(AppNotification.shortAgo("2026-12-30T09:00:00.000Z", now: now) == "3h")
        #expect(AppNotification.shortAgo("2026-12-28T12:00:00Z", now: now) == "2d")
        #expect(AppNotification.shortAgo("2026-11-01T12:00:00Z", now: now) == "Nov 1")
    }

    @Test func markAllSendsAnEmptyObject() throws {
        let data = try JSONEncoder().encode(MarkAllNotificationsRead())
        #expect(String(data: data, encoding: .utf8) == "{}")
    }
}

@MainActor
struct NotificationEndpointTests {
    @Test func routes() {
        #expect(APIEndpoint.notifications.path == "/notifications")
        #expect(APIEndpoint.notifications.method == .GET)
        #expect(APIEndpoint.notificationsUnreadCount.path == "/notifications/unread-count")
        #expect(APIEndpoint.markNotificationsRead.path == "/notifications/read")
        #expect(APIEndpoint.markNotificationsRead.method == .POST)
        #expect(APIEndpoint.notifications.requiresAuth)
        #expect(APIEndpoint.markNotificationsRead.requiresAuth)
    }
}

@MainActor
struct NotificationsViewModelTests {
    final class Calls { var marked = 0; var befores: [Int?] = [] }

    @Test func loadingListsThemAndMarksAllRead() async throws {
        let calls = Calls()
        let p = try page()
        let vm = NotificationsViewModel(
            fetchPage: { calls.befores.append($0); return p },
            fetchUnread: { 3 },
            markAll: { calls.marked += 1; return 0 }
        )
        await vm.refreshUnread()
        #expect(vm.badge == "3")
        await vm.load()
        #expect(vm.items.count == 4)
        #expect(calls.marked == 1)
        #expect(vm.unreadCount == 0)
        #expect(vm.badge == nil)
        // Still highlighted as new until the list reloads.
        #expect(vm.items[0].isUnread)
    }

    @Test func nothingUnreadMeansNothingMarked() async throws {
        let calls = Calls()
        let p = try page(#"{"notifications":[],"unread_count":0,"next_before":null}"#)
        let vm = NotificationsViewModel(fetchPage: { _ in p }, fetchUnread: { 0 }, markAll: { calls.marked += 1; return 0 })
        await vm.load()
        #expect(calls.marked == 0)
        #expect(vm.items.isEmpty && vm.errorMessage == nil)
    }

    @Test func aFailedLoadShowsAnErrorAndAFailedCheckKeepsTheBadge() async {
        struct Boom: Error {}
        var fail = false
        let vm = NotificationsViewModel(
            fetchPage: { _ in throw Boom() },
            fetchUnread: { if fail { throw Boom() }; return 5 },
            markAll: { 0 }
        )
        await vm.refreshUnread()
        fail = true
        await vm.refreshUnread()
        #expect(vm.unreadCount == 5)
        await vm.load()
        #expect(vm.errorMessage == "Couldn't load notifications.")
    }

    @Test func showOlderAppendsTheNextPage() async throws {
        let calls = Calls()
        let first = try page(#"{"notifications":[{"id":9,"kind":"follow","created_at":"2026-12-31T00:00:00Z","read_at":null,"actor_id":5,"actor_username":"a"}],"unread_count":0,"next_before":9}"#)
        let older = try page(#"{"notifications":[{"id":8,"kind":"follow","created_at":"2026-12-30T00:00:00Z","read_at":null,"actor_id":6,"actor_username":"b"}],"unread_count":0,"next_before":null}"#)
        let vm = NotificationsViewModel(
            fetchPage: { calls.befores.append($0); return $0 == nil ? first : older },
            fetchUnread: { 0 }, markAll: { 0 }
        )
        await vm.load()
        await vm.loadMore()
        #expect(vm.items.map(\.id) == [9, 8])
        #expect(vm.nextBefore == nil)
        #expect(calls.befores == [nil, 9])
    }

    @Test func badgeCapsAt99AndResetClears() {
        let vm = NotificationsViewModel(fetchPage: { _ in throw CancellationError() }, fetchUnread: { 0 }, markAll: { 0 })
        vm.unreadCount = 250
        #expect(vm.badge == "99+")
        vm.reset()
        #expect(vm.badge == nil && vm.items.isEmpty)
    }
}
