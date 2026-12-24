import Foundation
import Testing
@testable import NineByFour

// The Home ranking split: #1-20 on the wheel, #21 onward in the list, and
// artists with no clout under a "Not ranked yet" break (9by4app #224).
@MainActor
struct HomeRankingTests {
    private func artists(ranked: Int, unranked: Int) throws -> [Artist] {
        let rows = (0..<ranked).map { i in #"{"artist_id":\#(i + 1),"artist_name":"Artist \#(i + 1)","count":\#(100 - i)}"# }
            + (0..<unranked).map { i in #"{"artist_id":\#(ranked + i + 1),"artist_name":"Unranked \#(i + 1)","count":0}"# }
        return try JSONDecoder().decode([Artist].self, from: Data("[\(rows.joined(separator: ","))]".utf8))
    }

    @Test func wheelTakesTheFirstTwentyAndTheListStartsAt21() throws {
        let ranking = HomeRanking(artists: try artists(ranked: 25, unranked: 3))

        #expect(ranking.wheel.map(\.rank) == Array(1...20).map(Optional.some))
        #expect(ranking.ranked.map(\.rank) == [21, 22, 23, 24, 25])
        #expect(ranking.ranked.first?.artist.artistName == "Artist 21")
    }

    @Test func artistsWithNoCloutGoUnderTheBreakWithoutANumber() throws {
        let ranking = HomeRanking(artists: try artists(ranked: 25, unranked: 3))

        #expect(ranking.unranked.map(\.artist.artistName) == ["Unranked 1", "Unranked 2", "Unranked 3"])
        #expect(ranking.unranked.allSatisfy { $0.rank == nil })
    }

    @Test func aMissingCountIsNotRanked() throws {
        let list = try JSONDecoder().decode([Artist].self, from: Data(#"[{"artist_id":1,"artist_name":"A"}]"#.utf8))
        let ranking = HomeRanking(artists: list)
        #expect(ranking.wheel.isEmpty)
        #expect(ranking.unranked.map(\.id) == [1])
    }

    @Test func aSmallFilterFillsOnlyPartOfTheWheel() throws {
        // A filter with 4 ranked artists: the wheel holds 4, the rest are
        // not ranked, and there's no ranked list at all.
        let ranking = HomeRanking(artists: try artists(ranked: 4, unranked: 6))

        #expect(ranking.wheel.count == 4)
        #expect(ranking.ranked.isEmpty)
        #expect(ranking.unranked.count == 6)
    }

    @Test func anEmptyResultIsEmpty() {
        let ranking = HomeRanking(artists: [])
        #expect(ranking.wheel.isEmpty && ranking.ranked.isEmpty && ranking.unranked.isEmpty)
    }

    @Test func aFirstPageOfTwentyIsAllWheel() throws {
        // A page is 20 artists: the list under the wheel starts empty and
        // only fills once the next page loads.
        let ranking = HomeRanking(artists: try artists(ranked: 20, unranked: 0))
        #expect(ranking.wheel.count == 20)
        #expect(ranking.ranked.isEmpty && ranking.unranked.isEmpty)
    }
}
