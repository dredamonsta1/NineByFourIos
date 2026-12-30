import SwiftUI

/// A #bars annotation (Story 50): the quoted line, the note, and the song it's
/// from. Drawn inside FeedPostCard (which has the author header) and in the
/// #bars list. `onOpenSong` opens the song's lyrics.
struct LyricAnnotationCard: View {
    let annotation: LyricAnnotation
    let currentUserId: Int?
    var showSong = true
    var onOpenSong: ((Int) -> Void)?
    var onOpenBars: (() -> Void)?
    var onOpenPrompt: ((Int) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    onOpenBars?()
                } label: {
                    Text(Bars.tag)
                        .font(.caption.bold())
                        .foregroundStyle(Color.Theme.accentLight)
                }
                .buttonStyle(.plain)
                .disabled(onOpenBars == nil)

                if let promptId = annotation.promptId {
                    Button {
                        onOpenPrompt?(promptId)
                    } label: {
                        PromptChip(won: annotation.barOfWeek == true)
                    }
                    .buttonStyle(.plain)
                    .disabled(onOpenPrompt == nil)
                }
            }

            Text("“\(annotation.lineText)”")
                .font(.headline)
                .foregroundStyle(Color.Theme.textBright)
                .fixedSize(horizontal: false, vertical: true)

            if annotation.isArtist == true {
                ArtistNoteChip()
            }

            Text(annotation.body)
                .font(.subheadline)
                .foregroundStyle(Color.Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if showSong, let trackId = annotation.trackId {
                    Button {
                        onOpenSong?(trackId)
                    } label: {
                        HStack(spacing: 8) {
                            CachedAsyncImage(url: annotation.albumImageUrl?.fullImageURL, cornerRadius: 4)
                                .frame(width: 36, height: 36)
                                .clipped()
                            VStack(alignment: .leading, spacing: 1) {
                                Text(annotation.trackTitle ?? "Song")
                                    .font(.footnote.bold())
                                    .foregroundStyle(Color.Theme.textBright)
                                    .lineLimit(1)
                                Text(annotation.artistName ?? "")
                                    .font(.caption)
                                    .foregroundStyle(Color.Theme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Lyrics of \(annotation.trackTitle ?? "this song")")
                }
                Spacer(minLength: 0)
                UpvoteButton(annotation: annotation, currentUserId: currentUserId)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.Theme.bgInput)
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.Theme.accent).frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// "Artist's note": the song's own artist wrote this one.
struct ArtistNoteChip: View {
    var body: some View {
        Label("Artist's note", systemImage: "checkmark.seal.fill")
            .font(.caption2.bold())
            .textCase(.uppercase)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(Color.Theme.accentLight)
            .overlay(Capsule().stroke(Color.Theme.accent, lineWidth: 1))
    }
}

/// Upvote one annotation. Flips at once and rolls back if the server says no.
/// Guests and the note's author see the count but can't vote.
struct UpvoteButton: View {
    let annotation: LyricAnnotation
    let currentUserId: Int?

    @State private var voted: Bool
    @State private var count: Int
    @State private var busy = false

    init(annotation: LyricAnnotation, currentUserId: Int?) {
        self.annotation = annotation
        self.currentUserId = currentUserId
        _voted = State(initialValue: annotation.voted ?? false)
        _count = State(initialValue: annotation.voteCount ?? 0)
    }

    private var canVote: Bool {
        guard let currentUserId else { return false }
        return currentUserId != annotation.userId
    }

    var body: some View {
        Button {
            Task { await toggle() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: voted ? "arrowtriangle.up.fill" : "arrowtriangle.up")
                Text("\(count)")
            }
            .font(.caption.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(voted ? Color.Theme.textBright : Color.Theme.textSecondary)
            .background(voted ? Color.Theme.accent.opacity(0.2) : Color.clear)
            .overlay(Capsule().stroke(voted ? Color.Theme.accent : Color.Theme.borderDefault, lineWidth: 1))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!canVote || busy)
        .accessibilityLabel(voted ? "Remove upvote, \(count)" : "Upvote, \(count)")
    }

    @MainActor
    private func toggle() async {
        guard canVote, !busy else { return }
        let before = (voted, count)
        let next = !voted
        voted = next
        count = max(0, count + (next ? 1 : -1))
        busy = true
        defer { busy = false }
        do {
            let result = try await LyricsAPI.setVote(annotationId: annotation.id, voted: next)
            voted = result.voted
            count = result.voteCount
        } catch {
            (voted, count) = before
        }
    }
}

/// "Bar of the week entry", or the winner's "🏆 Bar of the week" (chartreuse,
/// like rank #1).
struct PromptChip: View {
    let won: Bool

    var body: some View {
        Text(won ? "🏆 BAR OF THE WEEK" : "BAR OF THE WEEK ENTRY")
            .font(.caption2.bold())
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(won ? Color.Theme.contrast : Color.clear))
            .overlay(Capsule().stroke(won ? Color.clear : Color.Theme.borderDefault, lineWidth: 1))
            .foregroundStyle(won ? Color.Theme.bgBase : Color.Theme.textSecondary)
    }
}
