import Foundation
import Observation

/// The PlayerBar's comments on whatever is playing: the markers along the
/// seek bar, and posting a new one at a frozen timestamp.
@Observable
@MainActor
final class SongCommentsViewModel {
    private(set) var markers: [SongComment] = []
    private(set) var isSending = false
    var errorMessage: String?
    /// The marker whose comment is showing above the bar, if any.
    private(set) var pinnedMarkerId: Int?
    /// The open comment sheet. Its time is frozen when the button is
    /// tapped, so typing doesn't drift the timestamp forward.
    var composer: Composer?

    struct Composer: Identifiable, Equatable {
        let id = UUID()
        let seconds: Double
        let anchor: SongCommentAnchor
        let trackTitle: String
    }

    /// Signed in, and the track has something on the server to pin to.
    static func showsCommentButton(for track: NowPlayingTrack?, isSignedIn: Bool) -> Bool {
        guard isSignedIn, let anchor = track?.commentAnchor else { return false }
        return !anchor.isEmpty
    }

    var pinnedMarker: SongComment? {
        markers.first { $0.id == pinnedMarkerId }
    }

    /// Tapping a dot shows its comment; tapping it again hides it.
    func toggleMarker(_ id: Int) {
        pinnedMarkerId = (pinnedMarkerId == id) ? nil : id
    }

    func unpin() { pinnedMarkerId = nil }

    func openComposer(for track: NowPlayingTrack, at seconds: Double) {
        guard let anchor = track.commentAnchor, !anchor.isEmpty else { return }
        composer = Composer(seconds: max(0, seconds), anchor: anchor, trackTitle: track.title)
    }

    /// A new track gets its own markers. A pinned comment or an open sheet
    /// from the last one must not carry over, or a comment could be pinned
    /// to the wrong song after a skip.
    func trackChanged(to track: NowPlayingTrack?) async {
        pinnedMarkerId = nil
        composer = nil
        markers = []
        await load(anchor: track?.commentAnchor)
    }

    /// Bumped on every load. A reply that arrives after a newer load started
    /// is dropped instead of drawing another song's markers. (Comparing
    /// anchors isn't enough: skipping A → B → A would accept A's first reply.)
    private var loadGeneration = 0

    func load(anchor: SongCommentAnchor?) async {
        loadGeneration += 1
        let generation = loadGeneration
        guard let anchor, !anchor.isEmpty else {
            markers = []
            return
        }
        do {
            let rows = try await SongCommentsAPI.comments(for: anchor)
            guard generation == loadGeneration else { return }
            markers = rows
            if let pinnedMarkerId, !rows.contains(where: { $0.id == pinnedMarkerId }) {
                self.pinnedMarkerId = nil
            }
        } catch {
            // Markers are extra. A failed load leaves the bar without them;
            // it doesn't stop playback or commenting.
            guard generation == loadGeneration else { return }
            markers = []
        }
    }

    /// Sends the comment and reloads the markers so it shows up at once.
    /// Returns false, with `errorMessage` set, when the server refuses it.
    func post(content raw: String, at seconds: Double, anchor: SongCommentAnchor) async -> Bool {
        let content = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty, !isSending, !anchor.isEmpty else { return false }
        guard content.count <= SongCommentsAPI.maxLength else {
            errorMessage = "Comments can be up to \(SongCommentsAPI.maxLength) characters."
            return false
        }
        isSending = true
        defer { isSending = false }
        errorMessage = nil
        do {
            try await SongCommentsAPI.post(
                NewSongComment(anchor: anchor, timestampSeconds: Int(max(0, seconds)), content: content)
            )
        } catch let APIError.httpError(_, message) where !message.isEmpty {
            // The server says why ("Comment is too long."), not just a code.
            errorMessage = message
            return false
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "Couldn't post your comment."
            return false
        } catch {
            errorMessage = "Couldn't post your comment. Check your connection."
            return false
        }
        await load(anchor: anchor)
        return true
    }
}
