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

    /// The anchor the markers were loaded for. A reply that arrives after
    /// the track changed is dropped instead of drawing the old song's markers.
    private var loadedAnchor: SongCommentAnchor?

    func load(anchor: SongCommentAnchor?) async {
        loadedAnchor = anchor
        guard let anchor, !anchor.isEmpty else {
            markers = []
            return
        }
        do {
            let rows = try await SongCommentsAPI.comments(for: anchor)
            guard loadedAnchor == anchor else { return }
            markers = rows
        } catch {
            // Markers are extra. A failed load leaves the bar without them;
            // it doesn't stop playback or commenting.
            guard loadedAnchor == anchor else { return }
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
