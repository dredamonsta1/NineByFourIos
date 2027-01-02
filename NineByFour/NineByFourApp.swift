import SwiftUI

@main
struct StanboxApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var authManager = AuthManager()
    @State private var audioPlayer = AudioPlayer()
    @State private var router = Router()
    @State private var pendingInvite = PendingInvite()
    @AppStorage(ThemeChoice.storageKey) private var themeChoice = ThemeChoice.system.rawValue

    var body: some Scene {
        WindowGroup {
            AuthGateView()
                .environment(authManager)
                .environment(audioPlayer)
                .environment(router)
                .environment(pendingInvite)
                .preferredColorScheme(ThemeChoice(stored: themeChoice).colorScheme)
                // Universal links (onstanbox.com/i/CODE) arrive here too.
                .onOpenURL { url in
                    pendingInvite.handle(url, signedIn: authManager.isAuthenticated)
                }
                // Push: re-send this phone's token on every signed-in start
                // (never prompts; the notifications screen asks the first time).
                .task(id: authManager.isAuthenticated) {
                    PushManager.shared.router = router
                    if authManager.isAuthenticated { await PushManager.shared.registerIfAllowed() }
                }
        }
    }
}
