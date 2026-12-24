import Foundation

struct Artist: Codable, Identifiable, Sendable {
    let artistId: Int
    let artistName: String
    var aka: String?
    var genre: String?
    var count: Int?
    var state: String?
    /// Set for every artist the server could place (nineByFourApi #183):
    /// `state` is only ever a US state now, so a non-US artist has a
    /// country and no state.
    var country: String?
    var region: String?
    var label: String?
    var imageUrl: String?
    var websiteUrl: String?
    var merchUrl: String?
    var newsletterUrl: String?
    var spotifyUrl: String?
    var appleMusicUrl: String?
    var albums: [Album]?

    var id: Int { artistId }

    /// Where the artist is from: their US state, otherwise their country.
    var place: String? {
        [state, country]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }

    enum CodingKeys: String, CodingKey {
        case artistId = "artist_id"
        case artistName = "artist_name"
        case aka
        case genre
        case count
        case state
        case country
        case region
        case label
        case imageUrl = "image_url"
        case websiteUrl = "website_url"
        case merchUrl = "merch_url"
        case newsletterUrl = "newsletter_url"
        case spotifyUrl = "spotify_url"
        case appleMusicUrl = "apple_music_url"
        case albums
    }
}

struct SingleArtistResponse: Codable, Sendable {
    let artist: Artist
}

struct PaginatedArtistResponse: Codable, Sendable {
    let artists: [Artist]
    var page: Int?
    var limit: Int?
    var totalCount: Int?
    var totalPages: Int?
    var hasMore: Bool?

    enum CodingKeys: String, CodingKey {
        case artists
        case page
        case limit
        // The server sends these camelCase (GET /api/artists). They were
        // snake_case here and always decoded as nil.
        case totalCount
        case totalPages
        case hasMore
    }
}
