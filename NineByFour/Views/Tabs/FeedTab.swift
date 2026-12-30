import SwiftUI

struct FeedTab: View {
    @Environment(AuthManager.self) private var authManager
    @State private var viewModel = FeedViewModel()
    @State private var showPostCreator = false
    @State private var selectedProfileUserId: Int?
    @State private var selectedArtistId: Int?
    /// Which feed is on screen, so switching tabs doesn't refetch it but
    /// signing in or out does.
    @State private var loadedSignedIn: Bool?
    /// #bars (Story 50): a song's lyrics, or the #bars list.
    @State private var lyricsRoute: LyricsRoute?
    @State private var showBars = false
    /// Bar of the week prompt page.
    @State private var promptRoute: PromptRoute?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.Theme.bgBase.ignoresSafeArea()

                if viewModel.isLoading && viewModel.posts.isEmpty {
                    LoadingStateView()
                } else if let error = viewModel.errorMessage, viewModel.posts.isEmpty {
                    ErrorStateView(message: error) {
                        Task { await reload() }
                    }
                } else if !isSignedIn && viewModel.posts.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color.Theme.textSecondary)
                        Text("Login to view your feed")
                            .foregroundStyle(Color.Theme.textSecondary)
                    }
                } else {
                    ScrollView {
                        // One continuous stream: no gaps between posts, a
                        // hairline above each one instead (X/Threads style).
                        // Posts pad themselves so the lines run edge to edge.
                        LazyVStack(spacing: 0) {
                            if isSignedIn {
                                FeedComposerBar(user: authManager.currentUser) {
                                    showPostCreator = true
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                            } else {
                                // Signed out: the public feed (StanBox news,
                                // album drops, new releases). Fans' posts stay
                                // behind sign-in, as on the web.
                                Text("StanBox news, drops and new releases. Log in to see what fans are posting.")
                                    .font(.footnote)
                                    .foregroundStyle(Color.Theme.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                            }

                            // Daily trivia: one card, gone on days without a question.
                            TriviaCard(isSignedIn: isSignedIn)
                                .padding(.horizontal, 16)

                            // New releases: one strip that scrolls away with
                            // the posts, instead of a post per release.
                            NewReleasesStrip(releases: viewModel.newReleases) { selectedArtistId = $0 }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 8)

                            ForEach(viewModel.posts, id: \.feedKey) { post in
                                FeedDivider()
                                switch post.postType {
                                case .album:
                                    AlbumDropCard(post: post) { selectedArtistId = $0 }
                                default:
                                FeedPostCard(
                                    post: post,
                                    currentUserId: authManager.currentUser?.id,
                                    onTapUsername: { userId in
                                        selectedProfileUserId = userId
                                    },
                                    onDelete: {
                                        Task {
                                            await viewModel.deletePost(
                                                type: post.postType.rawValue,
                                                id: post.id
                                            )
                                        }
                                    },
                                    onBlocked: { userId in
                                        viewModel.removePosts(byUserId: userId)
                                    },
                                    onOpenLyrics: { lyricsRoute = LyricsRoute(trackId: $0) },
                                    onOpenBars: { showBars = true },
                                    onOpenPrompt: { promptRoute = PromptRoute(id: $0) },
                                    onOpenArtist: { selectedArtistId = $0 }
                                )
                                }
                            }
                        }
                        .padding(.bottom, 16)
                    }
                    .refreshable {
                        await reload()
                    }
                }
            }
            .navigationTitle("Feed")
            .brandedNavBar()
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                if authManager.isAuthenticated {
                    ToolbarItem(placement: .topBarLeading) {
                        NavigationLink {
                            RoomsListView()
                        } label: {
                            Image(systemName: "mic.fill")
                        }
                        .accessibilityLabel("Live rooms")
                    }
                }
                if authManager.isAuthenticated {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            showPostCreator = true
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(Color.Theme.accent)
                        }
                    }
                }
            }
            .navigationDestination(item: $lyricsRoute) { route in
                LyricsView(trackId: route.trackId)
            }
            .navigationDestination(isPresented: $showBars) {
                BarsListView()
            }
            .navigationDestination(item: $promptRoute) { route in
                PromptView(promptId: route.id)
            }
            .sheet(isPresented: $showPostCreator) {
                PostCreatorView(viewModel: viewModel)
            }
            .sheet(item: Binding(
                get: { selectedProfileUserId.map { ProfileSheetItem(userId: $0) } },
                set: { selectedProfileUserId = $0?.userId }
            )) { item in
                UserProfileView(userId: item.userId)
            }
            .sheet(item: Binding(
                get: { selectedArtistId.map { ArtistSheetItem(artistId: $0) } },
                set: { selectedArtistId = $0?.artistId }
            )) { item in
                ArtistDetailSheet(artistId: item.artistId)
            }
        }
        .task(id: isSignedIn) {
            if viewModel.posts.isEmpty || loadedSignedIn != isSignedIn {
                await reload()
            }
        }
    }

    private var isSignedIn: Bool { authManager.isAuthenticated }

    private func reload() async {
        let signedIn = isSignedIn
        await viewModel.loadFeed(signedIn: signedIn)
        loadedSignedIn = signedIn
    }
}

struct PromptRoute: Identifiable, Hashable {
    let id: Int
}

private struct ArtistSheetItem: Identifiable {
    let artistId: Int
    var id: Int { artistId }
}

private struct ProfileSheetItem: Identifiable {
    let userId: Int
    var id: Int { userId }
}

/// The hairline between feed posts: one device pixel, full width.
private struct FeedDivider: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(Color.Theme.borderDefault)
            .frame(height: 1 / displayScale)
            .frame(maxWidth: .infinity)
    }
}
