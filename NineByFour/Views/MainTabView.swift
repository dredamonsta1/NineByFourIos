import SwiftUI

struct MainTabView: View {
    @State private var messagesViewModel = MessagesViewModel()
    @State private var comments = SongCommentsViewModel()
    @Environment(AudioPlayer.self) private var audioPlayer
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router

        TabView(selection: $router.selectedTab) {
            HomeTab()
                .playerBar(comments)
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(Router.Tab.home)

            FeedTab()
                .playerBar(comments)
                .tabItem {
                    Label("Feed", systemImage: "text.bubble.fill")
                }
                .tag(Router.Tab.feed)

            DiscoverTab()
                .playerBar(comments)
                .tabItem {
                    Label("Discover", systemImage: "magnifyingglass")
                }
                .tag(Router.Tab.discover)

            MessagesTab(viewModel: messagesViewModel)
                .playerBar(comments)
                .tabItem {
                    Label("Messages", systemImage: "envelope.fill")
                }
                .badge(messagesViewModel.totalUnreadCount)
                .tag(Router.Tab.messages)

            LibraryTab()
                .playerBar(comments)
                .tabItem {
                    Label("Library", systemImage: "square.stack.fill")
                }
                .tag(Router.Tab.library)

            ProfileTab()
                .playerBar(comments)
                .tabItem {
                    Label("Profile", systemImage: "person.fill")
                }
                .tag(Router.Tab.profile)
        }
        .tint(Color.Theme.accent)
        // Once for the app, not per tab: each tab draws its own bar, but the
        // comments load and the comment sheet happen here.
        .task(id: audioPlayer.currentTrack?.id) {
            await comments.trackChanged(to: audioPlayer.currentTrack)
        }
        .sheet(item: $comments.composer) { composer in
            SongCommentSheet(composer: composer, comments: comments)
        }
    }
}

private extension View {
    /// The player sits inside each tab, above the tab bar. Attached to the
    /// TabView itself it was drawn over the tab bar and swallowed its taps.
    func playerBar(_ comments: SongCommentsViewModel) -> some View {
        modifier(PlayerBarInset(comments: comments))
    }
}

private struct PlayerBarInset: ViewModifier {
    let comments: SongCommentsViewModel
    @Environment(AudioPlayer.self) private var audioPlayer

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if audioPlayer.currentTrack != nil {
                PlayerBar(comments: comments)
            }
        }
    }
}
