import SwiftUI

/// A song's lyrics with fans' notes (Story 50). Lines with notes are
/// highlighted; tapping one opens its notes, the artist's own first, then by
/// upvotes. Readable signed out; writing a note needs an account.
struct LyricsView: View {
    let trackId: Int
    @Environment(AuthManager.self) private var authManager
    @State private var viewModel = LyricsViewModel()
    @State private var openLine: Int?

    private var currentUserId: Int? { authManager.currentUser?.id }

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()
            if viewModel.page == nil && viewModel.isLoading {
                LoadingStateView()
            } else if let page = viewModel.page {
                content(page)
            } else if let error = viewModel.errorMessage {
                ErrorStateView(message: error) {
                    Task { await viewModel.load(trackId: trackId) }
                }
            }
        }
        .navigationTitle("Lyrics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await viewModel.load(trackId: trackId) }
    }

    private func content(_ page: LyricsPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    CachedAsyncImage(url: page.albumImageUrl?.fullImageURL, cornerRadius: 6)
                        .frame(width: 72, height: 72)
                        .clipped()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(page.title)
                            .font(.title3.bold())
                            .foregroundStyle(Color.Theme.textBright)
                        Text([page.artistName, page.albumName].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(Color.Theme.textSecondary)
                    }
                }

                if page.lines.isEmpty {
                    noLyrics(page)
                } else {
                    Text(authManager.isAuthenticated ? "Tap a line to read or add notes." : "Tap a line to read fans' notes.")
                        .font(.caption)
                        .foregroundStyle(Color.Theme.textSecondary)

                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(page.lines.enumerated()), id: \.offset) { index, line in
                            if Bars.isAnnotatable(line) {
                                lineRow(page: page, index: index, line: line)
                            } else {
                                Spacer().frame(height: 12)
                            }
                        }
                    }
                }

                if !page.lines.isEmpty && !page.detached.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Notes on lines that changed")
                            .font(.headline)
                            .foregroundStyle(Color.Theme.textBright)
                        Text("The artist edited or removed these lines since fans wrote about them.")
                            .font(.caption)
                            .foregroundStyle(Color.Theme.textSecondary)
                        ForEach(page.detached) { note in
                            NoteRow(note: note, currentUserId: currentUserId, showQuote: true, onDelete: nil)
                        }
                    }
                    .padding(.top, 12)
                }
            }
            .padding(16)
        }
    }

    /// No artist lyrics: fans quote the line; breakdowns of one line group together.
    @ViewBuilder
    private func noLyrics(_ page: LyricsPage) -> some View {
        Text("The artist hasn't added lyrics for this song, so fans quote the line they're breaking down.")
            .font(.subheadline)
            .foregroundStyle(Color.Theme.textSecondary)
        if authManager.isAuthenticated {
            BreakdownFormView(
                song: LyricSong(trackId: page.trackId, title: page.title, albumName: page.albumName,
                                artistId: page.artistId, artistName: page.artistName, hasLyrics: false)
            ) {
                Task { await viewModel.load(trackId: page.trackId) }
            }
        } else {
            Text("Sign in to break down a bar.").font(.footnote).foregroundStyle(Color.Theme.textSecondary)
        }
        if page.groups.isEmpty {
            Text("No breakdowns of this song yet.").font(.footnote).foregroundStyle(Color.Theme.textSecondary)
        }
        ForEach(page.groups) { group in
            VStack(alignment: .leading, spacing: 8) {
                Divider().overlay(Color.Theme.borderDefault)
                Text("“\(group.lineText)”")
                    .font(.headline)
                    .foregroundStyle(Color.Theme.textBright)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(group.annotations) { note in
                    NoteRow(note: note, currentUserId: currentUserId, showQuote: false) { id in
                        Task { await viewModel.delete(annotationId: id, trackId: page.trackId) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func lineRow(page: LyricsPage, index: Int, line: String) -> some View {
        let notes = page.notes(onLine: index)
        let isOpen = openLine == index
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { openLine = isOpen ? nil : index }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(line)
                    .font(.body)
                    .foregroundStyle(notes.isEmpty ? Color.Theme.textPrimary : Color.Theme.textBright)
                    .multilineTextAlignment(.leading)
                if !notes.isEmpty {
                    Text("\(notes.count)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .background(Capsule().fill(Color.Theme.accent))
                        .foregroundStyle(Color.Theme.textBright)
                }
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(notes.isEmpty ? Color.clear : Color.Theme.accent.opacity(0.15))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isOpen ? Color.Theme.accent : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint(notes.isEmpty ? "No notes yet" : "\(notes.count) notes")

        if isOpen {
            LineNotesPanel(
                notes: notes,
                currentUserId: currentUserId,
                canWrite: authManager.isAuthenticated,
                onWrite: { body in
                    try await viewModel.annotate(trackId: page.trackId, lineIndex: index, body: body)
                },
                onDelete: { id in
                    Task { await viewModel.delete(annotationId: id, trackId: page.trackId) }
                }
            )
            .padding(.vertical, 6)
        }
    }
}

private struct LineNotesPanel: View {
    let notes: [LyricAnnotation]
    let currentUserId: Int?
    let canWrite: Bool
    let onWrite: (String) async throws -> Void
    let onDelete: (Int) -> Void

    @State private var text = ""
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if notes.isEmpty {
                Text("No notes on this line yet.")
                    .font(.footnote)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
            ForEach(notes) { note in
                NoteRow(note: note, currentUserId: currentUserId, showQuote: false, onDelete: onDelete)
            }
            if canWrite {
                TextField("What's this line about?", text: $text, axis: .vertical)
                    .lineLimit(2...6)
                    .foregroundStyle(Color.Theme.textPrimary)
                    .padding(10)
                    .background(Color.Theme.bgInput)
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.Theme.borderDefault, lineWidth: 1))
                if let error {
                    Text(error).font(.caption).foregroundStyle(Color.Theme.error)
                }
                HStack {
                    Button {
                        Task { await submit() }
                    } label: {
                        Text(saving ? "Posting…" : "Post note")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.Theme.contrast)
                            .foregroundStyle(Color.Theme.bgBase)
                            .cornerRadius(8)
                    }
                    .disabled(trimmed.isEmpty || trimmed.count > Bars.maxNoteLength || saving)
                    Text("Also posts to the feed as #bars.")
                        .font(.caption2)
                        .foregroundStyle(Color.Theme.textSecondary)
                }
            } else {
                Text("Log in to add a note.")
                    .font(.footnote)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
        }
        .padding(12)
        .background(Color.Theme.bgCard)
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.Theme.borderDefault, lineWidth: 1))
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    @MainActor
    private func submit() async {
        saving = true
        error = nil
        defer { saving = false }
        do {
            try await onWrite(trimmed)
            text = ""
        } catch let apiError as APIError {
            error = apiError.errorDescription ?? "Couldn't save your note."
        } catch {
            self.error = "Couldn't save your note."
        }
    }
}

private struct NoteRow: View {
    let note: LyricAnnotation
    let currentUserId: Int?
    let showQuote: Bool
    let onDelete: ((Int) -> Void)?

    private var isMine: Bool { currentUserId != nil && currentUserId == note.userId }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showQuote {
                Text("“\(note.lineText)”")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.Theme.textBright)
            }
            HStack(spacing: 6) {
                Text("@\(note.username ?? "user")")
                    .font(.caption.bold())
                    .foregroundStyle(Color.Theme.textBright)
                if note.isArtist == true { ArtistNoteChip() }
                Spacer()
                Text(note.createdAt?.toDate()?.relativeString() ?? "")
                    .font(.caption2)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
            Text(note.body)
                .font(.subheadline)
                .foregroundStyle(Color.Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                UpvoteButton(annotation: note, currentUserId: currentUserId)
                if isMine, let onDelete {
                    Button("Delete", role: .destructive) { onDelete(note.id) }
                        .font(.caption)
                }
            }
        }
        .padding(.bottom, 6)
    }
}
