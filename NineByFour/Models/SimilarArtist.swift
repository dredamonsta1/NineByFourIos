import Foundation

/// One artist in the artist page's "Fans also love" strip, from
/// GET /artists/:id/related (shared Top 20s) or /artists/:id/similar
/// (shared genre tags, Story 29). Both send the same first four fields;
/// /similar adds the tags it matched on.
struct SimilarArtist: Codable, Identifiable, Equatable {
    let artistId: Int
    let artistName: String
    var imageUrl: String?
    var genre: String?
    var reasons: Reasons?

    var id: Int { artistId }

    struct Reasons: Codable, Equatable {
        var sharedTags: [String]?

        enum CodingKeys: String, CodingKey {
            case sharedTags = "shared_tags"
        }
    }

    enum CodingKeys: String, CodingKey {
        case artistId = "artist_id"
        case artistName = "artist_name"
        case imageUrl = "image_url"
        case genre, reasons
    }
}
