import Foundation
import Testing
import UserNotifications
@testable import NineByFour

// Push notifications (nineByFourApi #215): the phone's APNs token goes to
// POST /push/devices, and sign-out removes it with the token it had.

@MainActor
private final class Sent {
    var registered: [String] = []
    var removed: [(token: String, jwt: String)] = []
}

@MainActor
private func manager(signedIn: Bool = true, sent: Sent) -> PushManager {
    let defaults = UserDefaults(suiteName: "push-tests-\(UUID().uuidString)")!
    let m = PushManager(defaults: defaults)
    m.isSignedIn = { signedIn }
    m.sendRegister = { sent.registered.append($0) }
    m.sendRemove = { sent.removed.append(($0, $1)) }
    return m
}

@MainActor
struct PushTests {
    @Test func tokensAreLowercaseHex() {
        #expect(PushManager.hex(Data([0x00, 0xab, 0x0f, 0xff])) == "00ab0fff")
    }

    @Test func permissionFollowsTheSystemSetting() {
        #expect(PushManager.permission(for: .notDetermined) == .notAsked)
        #expect(PushManager.permission(for: .denied) == .denied)
        #expect(PushManager.permission(for: .authorized) == .allowed)
        #expect(PushManager.permission(for: .provisional) == .allowed)
    }

    @Test func debugBuildsUseTheSandbox() {
        #expect(PushManager.environment == "sandbox")
    }

    @Test func aNewTokenIsSavedAndSentWhenSignedIn() async {
        let sent = Sent()
        let m = manager(sent: sent)
        await m.didReceive(token: Data([0xde, 0xad, 0xbe, 0xef]))
        #expect(m.deviceToken == "deadbeef")
        #expect(sent.registered == ["deadbeef"])
    }

    @Test func signedOutItIsOnlySaved() async {
        let sent = Sent()
        let m = manager(signedIn: false, sent: sent)
        await m.didReceive(token: Data([0x01]))
        #expect(m.deviceToken == "01")
        #expect(sent.registered.isEmpty)
    }

    @Test func signingOutRemovesThisPhoneWithTheOldSignIn() async throws {
        let sent = Sent()
        let m = manager(sent: sent)
        await m.didReceive(token: Data([0xaa]))
        m.signedOut(jwt: "old-jwt")
        for _ in 0..<50 where sent.removed.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(sent.removed.count == 1)
        #expect(sent.removed.first?.token == "aa")
        #expect(sent.removed.first?.jwt == "old-jwt")
    }

    @Test func signingOutWithNoTokenOrNoSignInSendsNothing() async throws {
        let sent = Sent()
        manager(sent: sent).signedOut(jwt: "jwt")      // no token yet
        let m = manager(sent: sent)
        await m.didReceive(token: Data([0xaa]))
        m.signedOut(jwt: nil)                          // already signed out
        try await Task.sleep(for: .milliseconds(100))
        #expect(sent.removed.isEmpty)
    }

    @Test func aTappedPushOpensTheNotificationsScreen() {
        let router = Router()
        let m = manager(sent: Sent())
        m.router = router
        m.opened()
        #expect(router.selectedTab == .feed)
        #expect(router.notificationsRequested)
    }

    @Test func aPushWhileOpenBumpsTheCounter() {
        let m = manager(sent: Sent())
        m.arrivedWhileOpen()
        m.arrivedWhileOpen()
        #expect(m.receivedWhileOpen == 2)
    }

    @Test func theBadgeFollowsTheUnreadCount() async {
        var badges: [Int] = []
        let vm = NotificationsViewModel(
            fetchPage: { _ in throw APIError.networkError },
            fetchUnread: { 4 },
            markAll: { 0 },
            setBadge: { badges.append($0) }
        )
        await vm.refreshUnread()
        await vm.refreshUnread()   // same count: not set again
        vm.reset()
        #expect(badges == [4, 0])
    }

    @Test func routes() {
        #expect(APIEndpoint.registerPushDevice.path == "/push/devices")
        #expect(APIEndpoint.registerPushDevice.method == .POST)
        #expect(APIEndpoint.registerPushDevice.requiresAuth)
        #expect(APIEndpoint.removePushDevice(token: "ab").path == "/push/devices/ab")
        #expect(APIEndpoint.removePushDevice(token: "ab").method == .DELETE)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct PushRequestTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        /// Other suites share the Keychain, so leave it as it was found.
        private func restore(_ token: String?) {
            if let token { KeychainHelper.shared.saveToken(token) } else { KeychainHelper.shared.deleteToken() }
        }

        @Test func registeringPostsTheTokenAndEnvironment() async throws {
            StubURLProtocol.stub("POST", "/push/devices", status: 204, body: "")
            let before = KeychainHelper.shared.getToken()
            KeychainHelper.shared.saveToken("test-token")
            defer { restore(before) }
            try await PushManager().sendRegister("ab12")
            let req = try #require(StubURLProtocol.requests.last)
            #expect(StubURLProtocol.calls == ["POST /push/devices"])
            #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            let body = try #require(req.httpBody ?? req.httpBodyStream.map { stream in
                stream.open(); defer { stream.close() }
                var data = Data(); var buf = [UInt8](repeating: 0, count: 1024)
                while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: 1024); if n <= 0 { break }; data.append(buf, count: n) }
                return data
            })
            let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: String])
            #expect(json == ["token": "ab12", "environment": "sandbox"])
        }

        @Test func removingIsSignedWithTheTokenGivenEvenAfterSignOut() async throws {
            StubURLProtocol.stub("DELETE", "/push/devices/ab12", status: 204, body: "")
            let before = KeychainHelper.shared.getToken()
            KeychainHelper.shared.deleteToken()
            defer { restore(before) }
            try await PushManager().sendRemove("ab12", "old-jwt")
            #expect(StubURLProtocol.calls == ["DELETE /push/devices/ab12"])
            #expect(StubURLProtocol.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer old-jwt")
        }
    }
}
