import Foundation

/// A row from GET /albums/new-releases (Story 49): artists' StanBox drops
/// first (onStanbox), then catalog albums and EPs by clout.
struct NewRelease: Codable, Sendable {
    let albumId: Int
    let albumName: String
    var albumImageUrl: String?
    var releaseType: String?
    /// The API sends a date column as a timestamp ("2026-11-13T00:00:00.000Z");
    /// only the date part means anything.
    var releaseDate: String?
    let artistId: Int
    let artistName: String
    var artistImageUrl: String?
    var onStanbox: Bool?

    enum CodingKeys: String, CodingKey {
        case albumId = "album_id"
        case albumName = "album_name"
        case albumImageUrl = "album_image_url"
        case releaseType = "release_type"
        case releaseDate = "release_date"
        case artistId = "artist_id"
        case artistName = "artist_name"
        case artistImageUrl = "artist_image_url"
        case onStanbox = "on_stanbox"
    }

    /// The release day ("2026-11-13"), or nil.
    var releaseDay: String? {
        guard let releaseDate, releaseDate.count >= 10 else { return nil }
        let day = String(releaseDate.prefix(10))
        return day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil ? nil : day
    }
}
