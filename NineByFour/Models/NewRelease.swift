import Foundation

/// A row from GET /albums/new-releases (Story 49): artists' StanBox drops
/// first (onStanbox), then catalog albums and EPs by clout.
struct NewRelease: Codable, Identifiable, Sendable {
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
    /// When a StanBox drop went live; the date its tile shows.
    var droppedAt: String?
    var year: Int?

    var id: Int { albumId }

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
        case droppedAt = "dropped_at"
        case year
    }

    /// The release day ("2026-11-13"), or nil.
    var releaseDay: String? {
        guard let releaseDate, releaseDate.count >= 10 else { return nil }
        let day = String(releaseDate.prefix(10))
        return day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil ? nil : day
    }

    /// The tile's date: when a StanBox drop went live, else the release day.
    /// A release day is read at noon in the viewer's time zone, so it never
    /// shows as the day before.
    func shownDate(calendar: Calendar = .current) -> Date? {
        if onStanbox == true, let dropped = droppedAt?.toDate() { return dropped }
        return Self.noon(of: releaseDay, calendar: calendar)
    }

    static func noon(of day: String?, calendar: Calendar = .current) -> Date? {
        guard let day else { return nil }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}
