import SwiftUI

/// #bars: the newest lyric annotations on every song (Story 50).
struct BarsListView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var items: [LyricAnnotation] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var openSong: LyricsRoute?

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()
            if isLoading && items.isEmpty {
                LoadingStateView()
            } else if let errorMessage, items.isEmpty {
                ErrorStateView(message: errorMessage) { Task { await load() } }
            } else if items.isEmpty {
                Text("No #bars yet. Write a post with #bars to annotate a line from a song.")
                    .font(.subheadline)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(32)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        Text("Fans and artists on the lines that hit.")
                            .font(.subheadline)
                            .foregroundStyle(Color.Theme.textSecondary)
                        ForEach(items) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("@\(item.username ?? "user")")
                                        .font(.caption.bold())
                                        .foregroundStyle(Color.Theme.textBright)
                                    Spacer()
                                    Text(item.createdAt?.toDate()?.relativeString() ?? "")
                                        .font(.caption2)
                                        .foregroundStyle(Color.Theme.textSecondary)
                                }
                                LyricAnnotationCard(
                                    annotation: item,
                                    currentUserId: authManager.currentUser?.id,
                                    onOpenSong: { openSong = LyricsRoute(trackId: $0) }
                                )
                            }
                        }
                    }
                    .padding(16)
                }
                .refreshable { await load() }
            }
        }
        .navigationTitle("#bars")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationDestination(item: $openSong) { route in
            LyricsView(trackId: route.trackId)
        }
        .task { await load() }
    }

    @MainActor
    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await LyricsAPI.recent()
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load #bars."
        }
    }
}

/// Navigation value for a song's lyrics page.
struct LyricsRoute: Hashable, Identifiable {
    var id: Int { trackId }
    let trackId: Int
}
