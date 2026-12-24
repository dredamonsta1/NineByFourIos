import Foundation

/// One artist and their place in the current ranking (nil = not ranked).
struct RankedEntry: Identifiable {
    let rank: Int?
    let artist: Artist

    var id: Int { artist.artistId }
}

/// The Home ranking as one list in three parts, matching the web landing
/// (9by4app #224): #1-20 on the wheel, #21 onward in the list under it, and
/// then everyone with no clout under a "Not ranked yet" break.
///
/// Rank is positional within the current result set, so a filtered ranking
/// reads "#1 in Drill", not "#1 overall, filtered".
///
/// Why the break: everyone at 0 clout is tied, and the server orders ties by
/// name, so past the last artist with clout the order is only A-Z. Numbering
/// those rows would present the alphabet as a ranking.
struct HomeRanking {
    static let wheelSize = 20

    let wheel: [RankedEntry]
    let ranked: [RankedEntry]
    let unranked: [RankedEntry]

    init(artists: [Artist]) {
        let numbered = artists.enumerated().map { index, artist in
            RankedEntry(rank: (artist.count ?? 0) > 0 ? index + 1 : nil, artist: artist)
        }
        wheel = Array(numbered.prefix(Self.wheelSize)).filter { $0.rank != nil }
        let afterWheel = numbered.dropFirst(Self.wheelSize)
        // The wheel only takes ranked artists; any unranked ones in the
        // first 20 (a small filter) join the not-ranked list instead.
        let unrankedInTop = numbered.prefix(Self.wheelSize).filter { $0.rank == nil }
        ranked = afterWheel.filter { $0.rank != nil }
        unranked = unrankedInTop + afterWheel.filter { $0.rank == nil }
    }
}
