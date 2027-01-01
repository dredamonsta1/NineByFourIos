import Foundation
import Observation

/// The artist page's sideways strip of other artists, the same as the web's
/// "Fans Also Love" box (useSimilarArtists.js).
///
/// /related is Top 20 co-listing: the strongest signal, but sparse, and it
/// never includes an artist nobody has stanned yet. When it has fewer than
/// `fansEnough`, /similar (shared genre tags) fills the rest, and the strip
/// is titled "Similar artists" so it doesn't claim fan behaviour it lacks.
@Observable
final class SimilarArtistsViewModel {
    static let fansEnough = 4
    static let stripSize = 8

    static let fansTitle = "Fans also love"
    static let similarTitle = "Similar artists"

    var artists: [SimilarArtist] = []
    var title = fansTitle

    private var loadedFor: Int?

    @MainActor
    func load(artistId: Int) async {
        // Loaded already. A load that was cancelled (the view went away
        // mid-request) never sets this, so the next appearance tries again.
        guard loadedFor != artistId else { return }
        let limit = [URLQueryItem(name: "limit", value: String(Self.stripSize))]

        let related = await fetch(.relatedArtists(id: artistId), limit)
        guard !Task.isCancelled else { return }
        var similar: [SimilarArtist] = []
        if related.count < Self.fansEnough {
            similar = await fetch(.similarArtists(id: artistId), limit)
            guard !Task.isCancelled else { return }
        }
        apply(Self.combine(fans: related, similar: similar, excluding: artistId))
        loadedFor = artistId
    }

    private func apply(_ result: (artists: [SimilarArtist], title: String)) {
        artists = result.artists
        title = result.title
    }

    private func fetch(_ endpoint: APIEndpoint, _ query: [URLQueryItem]) async -> [SimilarArtist] {
        let rows: LossyArray<SimilarArtist>? = try? await APIClient.shared.request(
            endpoint: endpoint, queryItems: query
        )
        return rows?.elements ?? []
    }

    /// Fan picks first, then similar-sound picks not already shown, never the
    /// artist whose page this is, at most `stripSize`.
    static func combine(
        fans: [SimilarArtist], similar: [SimilarArtist], excluding artistId: Int
    ) -> (artists: [SimilarArtist], title: String) {
        var seen: Set<Int> = [artistId]
        let fanPicks = fans.filter { seen.insert($0.artistId).inserted }
        let soundPicks = similar.filter { seen.insert($0.artistId).inserted }
        let all = Array((fanPicks + soundPicks).prefix(stripSize))
        let usedSound = all.count > fanPicks.count
        return (all, usedSound ? similarTitle : fansTitle)
    }

    /// The line under a tile: "dream pop · indie pop" for a similar-sound
    /// pick (its first two shared tags), else the artist's first genre.
    static func reason(for artist: SimilarArtist) -> String? {
        let tags = (artist.reasons?.sharedTags ?? []).prefix(2).map(tagLabel)
        if !tags.isEmpty { return tags.joined(separator: " · ") }
        let genre = artist.genre?.split(separator: "/").first?.trimmingCharacters(in: .whitespaces)
        return genre?.isEmpty == false ? genre : nil
    }

    /// "dream-pop" → "dream pop", "r-and-b" → "R&B", "hip-hop" stays.
    static func tagLabel(_ slug: String) -> String {
        if slug == "r-and-b" { return "R&B" }
        if ["edm", "idm", "mpb"].contains(slug) { return slug.uppercased() }
        return slug.replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "hip hop", with: "hip-hop")
            .replacingOccurrences(of: #"\buk\b"#, with: "UK", options: .regularExpression)
    }
}
