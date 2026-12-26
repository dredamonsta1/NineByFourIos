import Foundation

/// An event, as this viewer may see it (Story 63 adds the rest).
///
/// - `userId` is nil for tour dates imported from Ticketmaster: they have no
///   StanBox poster. It was required up to 1.6, which is why the API only
///   sends imported dates when asked (`include=imported`).
/// - `address` is nil when the host keeps it from this viewer; then
///   `addressHiddenReason` says why, and `lat`/`lng` are rounded to ~1 km.
struct Event: Codable, Identifiable, Sendable, Equatable {
    let id: Int
    var userId: Int?
    let title: String
    let eventDate: String
    var eventTime: String?
    var venue: String?
    var city: String?
    var flyerUrl: String?
    var createdAt: String?
    var username: String?

    var address: String?
    var addressVisibility: String?
    var addressVisible: Bool?
    var addressHiddenReason: String?
    var lat: Double?
    var lng: Double?
    var distanceMi: Double?
    var ticketUrl: String?
    var source: String?
    var artistId: Int?
    var artistName: String?
    var myRsvp: String?
    var isMine: Bool?

    enum CodingKeys: String, CodingKey {
        case id = "event_id"
        case userId = "user_id"
        case title
        case eventDate = "event_date"
        case eventTime = "event_time"
        case venue
        case city
        case flyerUrl = "flyer_url"
        case createdAt = "created_at"
        case username
        case address
        case addressVisibility = "address_visibility"
        case addressVisible = "address_visible"
        case addressHiddenReason = "address_hidden_reason"
        case lat, lng
        case distanceMi = "distance_mi"
        case ticketUrl = "ticket_url"
        case source
        case artistId = "artist_id"
        case artistName = "artist_name"
        case myRsvp = "my_rsvp"
        case isMine = "is_mine"
    }

    /// A Ticketmaster tour date: tickets, not RSVPs.
    var isImported: Bool { (source ?? "stanbox") != "stanbox" }

    /// The host only approves RSVPs on events whose address is for approved guests.
    var needsApproval: Bool { addressVisibility == "approved" }

    /// Why the address is hidden, in words.
    var hiddenAddressNote: String? {
        switch addressHiddenReason {
        case "sign_in": return "Sign in to see the address"
        case "rsvp_approval": return "Address shared with approved guests"
        default: return nil
        }
    }
}

/// GET /events/nearby
struct NearbyEventsResponse: Decodable, Sendable {
    struct Center: Decodable, Sendable, Equatable {
        let lat: Double
        let lng: Double
    }
    let radiusMi: Double
    let center: Center
    let events: [Event]

    enum CodingKeys: String, CodingKey {
        case radiusMi = "radius_mi"
        case center, events
    }
}

/// One RSVP, as the host sees it.
struct EventRsvp: Decodable, Identifiable, Sendable, Equatable {
    let userId: Int
    let username: String
    var status: String

    var id: Int { userId }

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case username, status
    }
}

struct RsvpStatusResponse: Decodable, Sendable {
    let status: String?
}

/// POST /events answers with the event plus whether it made the Near me map.
struct CreatedEventResponse: Decodable, Sendable {
    let nearby: String?
}

/// "Near me" date ranges in the viewer's own time zone; the API takes the
/// phone's dates so "tonight" means the viewer's tonight.
enum EventDateRange: String, CaseIterable, Identifiable, Sendable {
    case any, tonight, weekend

    var id: String { rawValue }

    var label: String {
        switch self {
        case .any: return "Any day"
        case .tonight: return "Tonight"
        case .weekend: return "This weekend"
        }
    }

    func queryItems(now: Date = Date(), calendar: Calendar = .current) -> [URLQueryItem] {
        let today = calendar.startOfDay(for: now)
        let fmt = DateFormatter()
        fmt.calendar = calendar
        fmt.timeZone = calendar.timeZone
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        switch self {
        case .any:
            return []
        case .tonight:
            let d = fmt.string(from: today)
            return [URLQueryItem(name: "from", value: d), URLQueryItem(name: "to", value: d)]
        case .weekend:
            // Friday to Sunday; on a weekend day, from today to Sunday.
            let weekday = calendar.component(.weekday, from: today) // 1 Sun … 7 Sat
            let toFriday = weekday >= 2 && weekday <= 5 ? 6 - weekday : 0
            let toSunday = (8 - weekday) % 7
            let start = calendar.date(byAdding: .day, value: toFriday, to: today) ?? today
            let end = calendar.date(byAdding: .day, value: toSunday, to: today) ?? today
            return [URLQueryItem(name: "from", value: fmt.string(from: start)),
                    URLQueryItem(name: "to", value: fmt.string(from: end))]
        }
    }
}
