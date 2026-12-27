import SwiftUI

@main
struct StanboxApp: App {
    @State private var authManager = AuthManager()
    @State private var audioPlayer = AudioPlayer()
    @State private var router = Router()
    @State private var pendingInvite = PendingInvite()

    var body: some Scene {
        WindowGroup {
            AuthGateView()
                .environment(authManager)
                .environment(audioPlayer)
                .environment(router)
                .environment(pendingInvite)
                .preferredColorScheme(.dark)
                // Universal links (onstanbox.com/i/CODE) arrive here too.
                .onOpenURL { url in
                    pendingInvite.handle(url, signedIn: authManager.isAuthenticated)
                }
        }
    }
}
