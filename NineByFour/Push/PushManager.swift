import Foundation
import Observation
import UIKit
import UserNotifications

/// Push notifications: asks permission, sends this phone's APNs token to the
/// server, keeps the app icon badge in step with the bell, and opens the
/// notifications screen when a push is tapped.
///
/// Permission is asked the first time the notifications screen opens, so the
/// prompt has context. After that the token is re-sent every time the app
/// starts signed in, as Apple asks (tokens can change).
@Observable
final class PushManager {
    static let shared = PushManager()

    enum Permission: Equatable { case unknown, notAsked, allowed, denied }

    /// What the notifications screen shows (a "turned off" row when denied).
    var permission: Permission = .unknown
    /// Goes up each time a push arrives while the app is open, so the bell
    /// can refresh its count right away instead of at the next poll.
    var receivedWhileOpen = 0

    /// Debug builds talk to Apple's sandbox; TestFlight and App Store builds
    /// to production. The server sends each phone's pushes to the right one.
    #if DEBUG
    static let environment = "sandbox"
    #else
    static let environment = "production"
    #endif

    static let tokenKey = "pushDeviceToken"

    /// Set by the app so a tapped push can switch tabs.
    weak var router: Router?

    // Injected so tests can see what's sent without touching the network.
    @ObservationIgnored var sendRegister: @MainActor (String) async throws -> Void = { token in
        try await APIClient.shared.requestVoid(
            endpoint: .registerPushDevice,
            body: RegisterPushDevice(token: token, environment: PushManager.environment)
        )
    }
    @ObservationIgnored var sendRemove: @MainActor (_ token: String, _ jwt: String) async throws -> Void = { token, jwt in
        try await APIClient.shared.requestVoid(endpoint: .removePushDevice(token: token), bearer: jwt)
    }
    @ObservationIgnored var isSignedIn: @MainActor () -> Bool = { KeychainHelper.shared.getToken() != nil }
    @ObservationIgnored let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The last token Apple gave this phone.
    var deviceToken: String? { defaults.string(forKey: Self.tokenKey) }

    static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Permission

    @MainActor
    func refreshPermission() async {
        permission = Self.permission(for: await UNUserNotificationCenter.current().notificationSettings().authorizationStatus)
    }

    static func permission(for status: UNAuthorizationStatus) -> Permission {
        switch status {
        case .notDetermined: return .notAsked
        case .denied: return .denied
        case .authorized, .provisional, .ephemeral: return .allowed
        @unknown default: return .unknown
        }
    }

    /// Asks once (the first time the notifications screen opens), then
    /// registers with Apple if allowed.
    @MainActor
    func askIfNeeded() async {
        await refreshPermission()
        if permission == .notAsked {
            let granted = (try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .badge, .sound])) ?? false
            permission = granted ? .allowed : .denied
        }
        if permission == .allowed {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    /// On every signed-in start: re-registers if the person already said yes.
    /// Never prompts.
    @MainActor
    func registerIfAllowed() async {
        await refreshPermission()
        if permission == .allowed {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    // MARK: - Token

    /// Apple handed over this phone's token: remember it and, if signed in,
    /// tell the server. A failure is retried at the next start.
    @MainActor
    func didReceive(token data: Data) async {
        let token = Self.hex(data)
        defaults.set(token, forKey: Self.tokenKey)
        guard isSignedIn() else { return }
        try? await sendRegister(token)
    }

    /// Signing out: stop pushes to this phone for that account and clear the
    /// badge. `jwt` is read before the sign-out deletes it from the Keychain.
    @MainActor
    func signedOut(jwt: String?) {
        Self.setBadge(0)
        guard let jwt, let token = deviceToken else { return }
        let remove = sendRemove
        Task { try? await remove(token, jwt) }
    }

    // MARK: - Arriving and tapped pushes

    @MainActor
    func arrivedWhileOpen() {
        receivedWhileOpen += 1
    }

    /// A tapped push: messages open Messages (and the group), everything
    /// else the notifications screen. `type` and `groupId` come from the
    /// push's payload (nineByFourApi #216).
    @MainActor
    func opened(type: String? = nil, groupId: Int? = nil) {
        switch type {
        case "group_message": router?.openMessages(groupId: groupId)
        case "direct_message": router?.openMessages(groupId: nil)
        default: router?.openNotifications()
        }
    }

    @MainActor
    static func setBadge(_ count: Int) {
        UNUserNotificationCenter.current().setBadgeCount(max(0, count)) { _ in }
    }
}

struct RegisterPushDevice: Encodable {
    let token: String
    let environment: String
}

/// Hands Apple's callbacks to PushManager. Wired up in StanboxApp.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { await PushManager.shared.didReceive(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("Push registration failed: \(error.localizedDescription)")
    }

    // A push while the app is open still shows, and the bell refreshes.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        await MainActor.run { PushManager.shared.arrivedWhileOpen() }
        return [.banner, .list, .sound, .badge]
    }

    // Tapping a push opens what it's about: a chat, or the notifications.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let type = info["type"] as? String
        let groupId = (info["group_id"] as? Int) ?? (info["group_id"] as? NSNumber)?.intValue
        await MainActor.run { PushManager.shared.opened(type: type, groupId: groupId) }
    }
}
