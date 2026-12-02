import Foundation
import Observation

/// A song's lyrics page (Story 50): lines, notes per line, notes on lines
/// the artist has since changed.
@Observable
final class LyricsViewModel {
    var page: LyricsPage?
    var isLoading = false
    var errorMessage: String?

    @MainActor
    func load(trackId: Int) async {
        isLoading = true
        defer { isLoading = false }
        do {
            page = try await APIClient.shared.request(endpoint: .lyricsPage(trackId: trackId))
            errorMessage = nil
        } catch APIError.httpError(statusCode: 404, _) {
            errorMessage = "Song not found."
        } catch {
            errorMessage = "Couldn't load the lyrics."
        }
    }

    /// Posts a note on a line, then reloads so it lands in its place.
    /// Throws so the form can keep the text and show why.
    @MainActor
    func annotate(trackId: Int, lineIndex: Int, body: String) async throws {
        let _: LyricAnnotation = try await APIClient.shared.request(
            endpoint: .annotateLine(trackId: trackId),
            body: AnnotateLineBody(lineIndex: lineIndex, body: body)
        )
        await load(trackId: trackId)
    }

    @MainActor
    func delete(annotationId: Int, trackId: Int) async {
        do {
            try await APIClient.shared.requestVoid(endpoint: .deleteAnnotation(id: annotationId))
            await load(trackId: trackId)
        } catch {
            errorMessage = "Couldn't delete the note."
        }
    }
}

enum LyricsAPI {
    static func setVote(annotationId: Int, voted: Bool) async throws -> AnnotationVote {
        try await APIClient.shared.request(
            endpoint: voted ? .voteAnnotation(id: annotationId) : .unvoteAnnotation(id: annotationId)
        )
    }

    static func songs(matching query: String) async throws -> [LyricSong] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows: LossyArray<LyricSong> = try await APIClient.shared.request(
            endpoint: .lyricSongs,
            queryItems: q.isEmpty ? nil : [URLQueryItem(name: "q", value: q)]
        )
        return rows.elements
    }

    static func recent(limit: Int = 30) async throws -> [LyricAnnotation] {
        let rows: LossyArray<LyricAnnotation> = try await APIClient.shared.request(
            endpoint: .recentBars,
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        return rows.elements
    }
}
