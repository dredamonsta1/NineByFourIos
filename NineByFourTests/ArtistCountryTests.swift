import Foundation
import Testing
@testable import NineByFour

// Story 57 on iOS: the server keeps countries in `country` now and `state`
// only ever holds a US state (nineByFourApi #183), so a non-US artist would
// otherwise show no location at all.
@MainActor
struct ArtistCountryTests {
    // Trimmed from the live API, 2026-12-24 (GET /artists?search=Adele).
    private static let adele = #"{"artist_id":60,"artist_name":"Adele","genre":"Pop / Soul","count":1,"state":null,"country":"United Kingdom","region":"United Kingdom"}"#

    private func decode(_ json: String) throws -> Artist {
        try JSONDecoder().decode(Artist.self, from: Data(json.utf8))
    }

    @Test func decodesTheCountry() throws {
        let artist = try decode(Self.adele)
        #expect(artist.country == "United Kingdom")
        #expect(artist.state == nil)
    }

    @Test func aNonUSArtistIsPlacedByTheirCountry() throws {
        #expect(try decode(Self.adele).place == "United Kingdom")
    }

    @Test func aUSArtistIsPlacedByTheirStateNotTheCountry() throws {
        let artist = try decode(#"{"artist_id":1,"artist_name":"Eminem","state":"Michigan","country":"United States"}"#)
        #expect(artist.place == "Michigan")
    }

    @Test func blankValuesDontCount() throws {
        let artist = try decode(#"{"artist_id":2,"artist_name":"X","state":" ","country":"Jamaica"}"#)
        #expect(artist.place == "Jamaica")
    }

    @Test func noLocationAtAll() throws {
        #expect(try decode(#"{"artist_id":3,"artist_name":"Y"}"#).place == nil)
    }

    @Test func olderResponsesWithoutTheFieldStillDecode() throws {
        let artist = try decode(#"{"artist_id":85,"artist_name":"Michael Jackson","state":"Indiana"}"#)
        #expect(artist.country == nil)
        #expect(artist.place == "Indiana")
    }
}
