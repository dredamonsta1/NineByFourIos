import Foundation
import Testing
@testable import NineByFour

// Group chats (nineByFourApi #216). JSON is the API's, from the local run on
// 2026-12-31.

private let listJSON = #"""
{"groups":[{"id":1,"name":"Late night","owner_id":4,"updated_at":"2026-12-31T12:05:02.135Z","muted":false,"member_count":3,
 "preview_members":[{"user_id":4,"username":"fanone","profile_image":null},{"user_id":5,"username":"fantwo","profile_image":null}],
 "last_message":"fanone added StanBox","last_kind":"system","last_message_at":"2026-12-31T12:05:02.134Z",
 "last_sender_username":"fanone","unread_count":2}]}
"""#

private let pageJSON = #"""
{"messages":[
 {"id":1,"group_id":1,"sender_id":4,"kind":"system","content":"fanone started the group","share_type":null,"share_id":null,
  "created_at":"2026-12-31T12:04:54.120Z","sender_username":"fanone","sender_image":null,"share":null},
 {"id":3,"group_id":1,"sender_id":4,"kind":"text","content":"","share_type":"album","share_id":1,
  "created_at":"2026-12-31T12:05:02.110Z","sender_username":"fanone","sender_image":null,
  "share":{"title":"Load It Up Vol 01","subtitle":"03 Greedo","image_url":null,"artist_id":1}}
],"has_more":true}
"""#

private let detailJSON = #"""
{"id":1,"name":"Late night","owner_id":4,"muted":false,"members":[
 {"user_id":4,"username":"fanone","profile_image":null,"joined_at":"2026-12-31T12:04:54.117Z"},
 {"user_id":5,"username":"fantwo","profile_image":null,"joined_at":"2026-12-31T12:04:54.117Z"}]}
"""#

private func decode<T: Decodable>(_ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

private func body(_ request: URLRequest?) -> [String: Any]? {
    guard let request else { return nil }
    var data = request.httpBody
    if data == nil, let stream = request.httpBodyStream {
        stream.open(); defer { stream.close() }
        var d = Data(); var buf = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: 1024); if n <= 0 { break }; d.append(buf, count: n) }
        data = d
    }
    return data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
}

@MainActor
struct GroupChatTests {
    @Test func decodesTheListWithItsLines() throws {
        let r: GroupsResponse = try decode(listJSON)
        let g = try #require(r.groups.first)
        #expect(g.name == "Late night")
        #expect(g.unreadCount == 2)
        #expect(g.previewLine == "fanone added StanBox")
        #expect(g.memberLine == "fanone and fantwo")
    }

    @Test func linesForOtherCases() {
        var g = ChatGroup(id: 1, name: "x", ownerId: 4, muted: false, memberCount: 6,
                          previewMembers: [GroupMember(userId: 5, username: "a"), GroupMember(userId: 6, username: "b")],
                          lastMessage: "", lastKind: "text", lastMessageAt: nil, lastSenderUsername: "a", unreadCount: 0)
        #expect(g.memberLine == "a, b and 3 others")
        #expect(g.previewLine == "a: shared something")
        g.lastKind = nil
        #expect(g.previewLine == "No messages yet")
        g.memberCount = 1
        g.previewMembers = nil
        #expect(g.memberLine == "Just you")
    }

    @Test func decodesMessagesWithSystemLinesAndCards() throws {
        let page: GroupMessagesPage = try decode(pageJSON)
        #expect(page.hasMore)
        #expect(page.messages[0].isSystem)
        #expect(page.messages[1].share == ShareCard(title: "Load It Up Vol 01", subtitle: "03 Greedo", imageUrl: nil, artistId: 1))
    }

    @Test func routes() {
        #expect(APIEndpoint.groups.path == "/groups")
        #expect(APIEndpoint.createGroup.method == .POST)
        #expect(APIEndpoint.renameGroup(id: 1).method == .PATCH)
        #expect(APIEndpoint.muteGroup(id: 1).path == "/groups/1/mute")
        #expect(APIEndpoint.removeGroupMember(groupId: 1, userId: 5).path == "/groups/1/members/5")
        #expect(APIEndpoint.removeGroupMember(groupId: 1, userId: 5).method == .DELETE)
        #expect(APIEndpoint.sendGroupMessage(id: 1).method == .POST)
        #expect(APIEndpoint.groupMessages(id: 1).method == .GET)
        #expect(APIEndpoint.markGroupRead(id: 1).path == "/groups/1/read")
    }

    @Test func theTabBadgeCountsDirectAndGroups() throws {
        let vm = MessagesViewModel()
        vm.unreadCount = 1
        vm.groups = try (decode(listJSON) as GroupsResponse).groups
        #expect(vm.groupUnreadCount == 2)
        #expect(vm.totalUnreadCount == 3)
        vm.reset()
        #expect(vm.totalUnreadCount == 0)
    }

    @Test func aTappedMessagePushOpensMessages() {
        let router = Router()
        let push = PushManager(defaults: UserDefaults(suiteName: "group-push-\(UUID().uuidString)")!)
        push.router = router
        push.opened(type: "group_message", groupId: 7)
        #expect(router.selectedTab == .messages)
        #expect(router.pendingGroupId == 7)
        router.pendingGroupId = nil
        push.opened(type: "direct_message")
        #expect(router.selectedTab == .messages)
        #expect(router.pendingGroupId == nil)
        push.opened(type: nil)
        #expect(router.selectedTab == .feed)
        #expect(router.notificationsRequested)
    }

    @Test func newGroupNeedsANameAndSomeone() {
        let vm = NewGroupViewModel()
        #expect(!vm.canCreate)
        vm.name = "  "
        vm.toggle(5)
        #expect(!vm.canCreate)
        vm.name = "Late night"
        #expect(vm.canCreate)
        for id in 10..<20 { vm.toggle(id) }
        #expect(vm.selected.count == GroupLimits.maxMembers - 1)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct GroupRequestTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        private func signedIn<T>(_ work: () async throws -> T) async rethrows -> T {
            let before = KeychainHelper.shared.getToken()
            KeychainHelper.shared.saveToken("test-token")
            defer { if let before { KeychainHelper.shared.saveToken(before) } else { KeychainHelper.shared.deleteToken() } }
            return try await work()
        }

        @Test func openingAChatLoadsItAndMarksItRead() async {
            StubURLProtocol.stub("GET", "/groups/1/messages", body: pageJSON)
            StubURLProtocol.stub("POST", "/groups/1/read", body: #"{"unread_count":0}"#)
            let vm = GroupChatViewModel(groupId: 1)
            let marked = await signedIn { await vm.loadLatest() }
            #expect(marked)
            #expect(vm.messages.map(\.id) == [1, 3])
            #expect(vm.hasMore)
            #expect(StubURLProtocol.calls == ["GET /groups/1/messages", "POST /groups/1/read"])
            // Nothing new on the next check: not marked again, nothing to refresh.
            let again = await signedIn { await vm.loadLatest() }
            #expect(!again)
            #expect(StubURLProtocol.calls.filter { $0 == "POST /groups/1/read" }.count == 1)
        }

        @Test func aChatOpenedFromAPushLoadsItsOwnName() async {
            StubURLProtocol.stub("GET", "/groups/1", body: detailJSON)
            let vm = GroupChatViewModel(groupId: 1)
            await signedIn { await vm.loadName() }
            #expect(vm.name == "Late night")
        }

        @Test func earlierMessagesPageBack() async {
            StubURLProtocol.stub("GET", "/groups/1/messages", body: pageJSON)
            StubURLProtocol.stub("POST", "/groups/1/read", body: #"{"unread_count":0}"#)
            let vm = GroupChatViewModel(groupId: 1)
            await signedIn {
                await vm.loadLatest()
                await vm.loadOlder()
            }
            #expect(StubURLProtocol.requests.last?.url?.query == "before=1")
        }

        @Test func sendingPostsTheTextAndShowsIt() async throws {
            StubURLProtocol.stub("POST", "/groups/1/messages", status: 201, body: #"{"id":9,"group_id":1,"sender_id":4,"kind":"text","content":"pulling up","created_at":"2026-12-31T12:10:00.000Z","sender_username":"fanone","share":null}"#)
            let vm = GroupChatViewModel(groupId: 1)
            vm.newMessageText = "  pulling up "
            await signedIn { await vm.send() }
            #expect(body(StubURLProtocol.requests.last) as? [String: String] == ["content": "pulling up"])
            #expect(vm.messages.map(\.content) == ["pulling up"])
            #expect(vm.newMessageText.isEmpty)
        }

        @Test func sharingAnAlbumSendsACard() async throws {
            StubURLProtocol.stub("POST", "/groups/1/messages", status: 201, body: #"{"id":12,"group_id":1,"sender_id":4,"kind":"text","content":"","created_at":"2026-12-31T12:10:00.000Z","sender_username":"fanone","share":{"title":"Netflix & Deal","subtitle":"03 Greedo","image_url":null,"artist_id":1}}"#)
            let vm = GroupChatViewModel(groupId: 1)
            let ok = await signedIn { await vm.share(type: "album", id: 12) }
            #expect(ok)
            let sent = try #require(body(StubURLProtocol.requests.last))
            #expect(sent["content"] as? String == "")
            #expect(sent["share_type"] as? String == "album")
            #expect(sent["share_id"] as? Int == 12)
            #expect(vm.messages.first?.share?.title == "Netflix & Deal")
        }

        @Test func aPlainMessageSendsNoShareFields() async throws {
            StubURLProtocol.stub("POST", "/groups/1/messages", status: 201, body: #"{"id":13,"group_id":1,"sender_id":4,"kind":"text","content":"yo","created_at":"2026-12-31T12:10:00.000Z","share":null}"#)
            let vm = GroupChatViewModel(groupId: 1)
            vm.newMessageText = "yo"
            await signedIn { await vm.send() }
            #expect(body(StubURLProtocol.requests.last)?.keys.sorted() == ["content"])
        }

        @Test func thePickerSearchesArtistsThenListsTheirAlbums() async {
            StubURLProtocol.stub("GET", "/artists", body: #"{"artists":[{"artist_id":1,"artist_name":"03 Greedo","image_url":null}]}"#)
            StubURLProtocol.stub("GET", "/artists/1", body: #"{"artist":{"artist_id":1,"artist_name":"03 Greedo","albums":[{"album_id":12,"artist_id":1,"album_name":"Netflix & Deal","year":2019}]}}"#)
            let vm = SharePickerViewModel()
            vm.query = "g"
            await vm.search()
            #expect(StubURLProtocol.calls.isEmpty)
            vm.query = "greedo"
            await vm.search()
            let q = StubURLProtocol.requests.last?.url?.query ?? ""
            #expect(q.contains("search=greedo") && q.contains("limit=8"))
            #expect(vm.results.map(\.artistName) == ["03 Greedo"])
            await vm.open(vm.results[0])
            #expect(vm.albums?.map(\.albumName) == ["Netflix & Deal"])
            #expect(vm.albums?.first?.year == "2019")
        }

        @Test func startingAGroupOffersOnlyMutualsAndSendsTheIds() async throws {
            StubURLProtocol.stub("GET", "/users/4/following", body: #"[{"user_id":6,"username":"zed"},{"user_id":5,"username":"fantwo"},{"user_id":8,"username":"oneway"}]"#)
            StubURLProtocol.stub("GET", "/users/4/followers", body: #"[{"user_id":5,"username":"fantwo"},{"user_id":6,"username":"zed"}]"#)
            StubURLProtocol.stub("POST", "/groups", status: 201, body: detailJSON)
            let vm = NewGroupViewModel()
            await signedIn { await vm.loadPeople(userId: 4) }
            #expect(vm.people?.map(\.username) == ["fantwo", "zed"])
            vm.name = " Late night "
            vm.toggle(6)
            vm.toggle(5)
            let g = await signedIn { await vm.create() }
            #expect(g?.id == 1)
            let sent = try #require(body(StubURLProtocol.requests.last))
            #expect(sent["name"] as? String == "Late night")
            #expect(sent["user_ids"] as? [Int] == [5, 6])
        }

        @Test func aRefusalShowsTheServersReason() async {
            StubURLProtocol.stub("POST", "/groups", status: 403, body: #"{"message":"You can only add people you follow who follow you back."}"#)
            let vm = NewGroupViewModel()
            vm.name = "x"
            vm.toggle(5)
            let g = await signedIn { await vm.create() }
            #expect(g == nil)
            #expect(vm.errorMessage == "You can only add people you follow who follow you back.")
        }

        @Test func detailsRenameMuteAndLeave() async throws {
            StubURLProtocol.stub("GET", "/groups/1", body: detailJSON)
            StubURLProtocol.stub("PATCH", "/groups/1", body: detailJSON.replacingOccurrences(of: "\"Late night\"", with: "\"Late night listening\""))
            StubURLProtocol.stub("PATCH", "/groups/1/mute", body: #"{"muted":true}"#)
            StubURLProtocol.stub("DELETE", "/groups/1/members/4", body: #"{"left":true,"group_deleted":false}"#)
            let vm = GroupDetailsViewModel(groupId: 1)
            await signedIn { await vm.load() }
            #expect(vm.isOwner(4))
            #expect(!vm.isOwner(5))
            #expect(vm.room == 8)
            await signedIn { await vm.rename(" Late night listening ") }
            #expect(body(StubURLProtocol.requests.last) as? [String: String] == ["name": "Late night listening"])
            #expect(vm.detail?.name == "Late night listening")
            await signedIn { await vm.toggleMute() }
            #expect(body(StubURLProtocol.requests.last) as? [String: Bool] == ["muted": true])
            #expect(vm.detail?.muted == true)
            let left = await signedIn { await vm.leave(me: 4) }
            #expect(left)
            #expect(StubURLProtocol.calls.last == "DELETE /groups/1/members/4")
        }
    }
}
