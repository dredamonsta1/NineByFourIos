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

    /// Any of one artist's songs, lyrics or not, filtered by title.
    static func songs(artistId: Int, matching query: String) async throws -> [LyricSong] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var items = [URLQueryItem(name: "artist_id", value: String(artistId))]
        if !q.isEmpty { items.append(URLQueryItem(name: "q", value: q)) }
        let rows: LossyArray<LyricSong> = try await APIClient.shared.request(endpoint: .lyricSongs, queryItems: items)
        return rows.elements
    }

    /// Artists by name, for the breakdown song picker.
    static func artists(matching query: String) async throws -> [Artist] {
        let response: PaginatedArtistResponse = try await APIClient.shared.request(
            endpoint: .artists,
            queryItems: [
                URLQueryItem(name: "search", value: query),
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "limit", value: "8"),
            ]
        )
        return response.artists
    }

    @discardableResult
    static func postBreakdown(trackId: Int, body: BreakdownBody) async throws -> LyricAnnotation {
        try await APIClient.shared.request(endpoint: .annotateLine(trackId: trackId), body: body)
    }

    static func prompts() async throws -> [BarPrompt] {
        let rows: LossyArray<BarPrompt> = try await APIClient.shared.request(endpoint: .barPrompts)
        return rows.elements
    }

    static func prompt(id: Int) async throws -> BarPromptPage {
        try await APIClient.shared.request(endpoint: .barPrompt(id: id))
    }

    static func recent(limit: Int = 30) async throws -> [LyricAnnotation] {
        let rows: LossyArray<LyricAnnotation> = try await APIClient.shared.request(
            endpoint: .recentBars,
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        return rows.elements
    }
}
