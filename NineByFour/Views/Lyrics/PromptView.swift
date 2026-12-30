import SwiftUI

/// One Bar of the week: the prompt, a form to enter while it's open (3
/// entries each), and the entries, most upvotes first. When it closes the
/// top entry wins.
struct PromptView: View {
    let promptId: Int
    @Environment(AuthManager.self) private var authManager
    @State private var page: BarPromptPage?
    @State private var loading = true
    @State private var failed = false
    @State private var lyricsRoute: LyricsRoute?

    private var currentUserId: Int? { authManager.currentUser?.id }

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()
            if let page {
                content(page)
            } else if loading {
                LoadingStateView()
            } else if failed {
                ErrorStateView(message: "Couldn't load the prompt.") { Task { await load() } }
            }
        }
        .navigationTitle("Bar of the week")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationDestination(item: $lyricsRoute) { route in
            LyricsView(trackId: route.trackId)
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func content(_ page: BarPromptPage) -> some View {
        let p = page.prompt
        let mine = page.entries.filter { $0.userId != nil && $0.userId == currentUserId }.count
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("🎤 BAR OF THE WEEK").font(.caption2.bold()).foregroundStyle(Color.Theme.accentLight)
                    Text(p.title).font(.title3.bold()).foregroundStyle(Color.Theme.textBright)
                    if let body = p.body, !body.isEmpty {
                        Text(body).font(.subheadline).foregroundStyle(Color.Theme.textPrimary)
                    }
                    Text(status(p)).font(.caption).foregroundStyle(Color.Theme.textSecondary)
                }

                if p.isOpen() {
                    if !authManager.isAuthenticated {
                        Text("Sign in to enter or vote.").font(.footnote).foregroundStyle(Color.Theme.textSecondary)
                    } else if mine >= 3 {
                        Text("You've entered 3 times, the most for one prompt. Vote on the others.")
                            .font(.footnote).foregroundStyle(Color.Theme.textSecondary)
                    } else {
                        Text("Enter").font(.headline).foregroundStyle(Color.Theme.textBright)
                        BreakdownFormView(promptId: p.id) { Task { await load() } }
                    }
                }

                Text(page.entries.count == 1 ? "1 entry" : "\(page.entries.count) entries")
                    .font(.headline)
                    .foregroundStyle(Color.Theme.textBright)
                if page.entries.isEmpty {
                    Text("No entries yet.").font(.footnote).foregroundStyle(Color.Theme.textSecondary)
                }
                ForEach(page.entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("@\(entry.username ?? "")").font(.caption.bold()).foregroundStyle(Color.Theme.textSecondary)
                        LyricAnnotationCard(
                            annotation: entry,
                            currentUserId: currentUserId,
                            onOpenSong: { lyricsRoute = LyricsRoute(trackId: $0) }
                        )
                    }
                }
            }
            .padding(16)
        }
    }

    private func status(_ p: BarPrompt) -> String {
        if p.isOpen() { return "Closes \(FeedActivities.formatClose(p.endsAt)). The top-voted entry wins." }
        if p.decidedAt == nil { return "Closed. The winner is picked shortly." }
        return p.winnerAnnotationId == nil ? "Closed with no entries." : "Closed. The winner is first below."
    }

    @MainActor
    private func load() async {
        do {
            page = try await LyricsAPI.prompt(id: promptId)
            failed = false
        } catch {
            if page == nil { failed = true }
        }
        loading = false
    }
}
