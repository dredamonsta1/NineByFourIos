import CoreLocation
import Foundation
import Observation

/// "Near me" (Story 63): events within 25 miles, closest first.
///
/// The phone's location (asked for only on tap) is rounded to ~1 km here,
/// before it's sent, and never saved. Or a typed city / ZIP. Only events from
/// verified artists, approved hosts and Ticketmaster tour dates have a place
/// on the map, so only they show here.
@MainActor
@Observable
final class NearbyEventsViewModel {
    enum Status: Equatable {
        case idle, locating, loading, ready, denied, notFound
        case failed(String)
    }

    private enum Where: Equatable {
        case here(lat: Double, lng: Double)
        case place(String)
    }

    private(set) var status: Status = .idle
    private(set) var events: [Event] = []
    private(set) var center: NearbyEventsResponse.Center?
    private(set) var radiusMi: Double = 25
    var when: EventDateRange = .any
    var place = ""

    private var last: Where?
    private var searchToken = 0
    private let location: LocationProviding

    init(location: LocationProviding? = nil) {
        self.location = location ?? OneShotLocation()
    }

    var hasSearched: Bool { last != nil }

    static func rounded(_ x: Double) -> Double { (x * 100).rounded() / 100 }

    /// Ask for the phone's location, then search there.
    func searchHere() async {
        status = .locating
        do {
            let c = try await location.currentCoordinate()
            await run(.here(lat: Self.rounded(c.latitude), lng: Self.rounded(c.longitude)))
        } catch LocationError.denied {
            status = .denied
        } catch {
            status = .failed("Couldn't get your location. Try typing a city or ZIP.")
        }
    }

    func searchPlace() async {
        let trimmed = place.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await run(.place(String(trimmed.prefix(120))))
    }

    /// Same place, new dates.
    func setWhen(_ range: EventDateRange) async {
        when = range
        if let last { await run(last) }
    }

    /// After an RSVP reloads an event, keep its distance.
    func replace(_ event: Event) {
        guard let i = events.firstIndex(where: { $0.id == event.id }) else { return }
        var updated = event
        updated.distanceMi = events[i].distanceMi
        events[i] = updated
    }

    private func run(_ target: Where) async {
        last = target
        searchToken += 1
        let mine = searchToken
        status = .loading
        var items: [URLQueryItem]
        switch target {
        case .here(let lat, let lng):
            items = [URLQueryItem(name: "lat", value: String(lat)), URLQueryItem(name: "lng", value: String(lng))]
        case .place(let p):
            items = [URLQueryItem(name: "place", value: p)]
        }
        items += when.queryItems()
        do {
            let res: NearbyEventsResponse = try await APIClient.shared.request(endpoint: .eventsNearby, queryItems: items)
            guard mine == searchToken else { return }
            events = res.events
            center = res.center
            radiusMi = res.radiusMi
            status = .ready
        } catch let APIError.httpError(code, _) where code == 404 {
            guard mine == searchToken else { return }
            status = .notFound
        } catch {
            guard mine == searchToken else { return }
            status = .failed("Couldn't load events near you.")
        }
    }
}

/// RSVPs for one event (Story 63). For events whose address is for approved
/// guests, the RSVP waits for the host; otherwise it's approved at once.
enum EventRsvpActions {
    /// RSVP (or withdraw), then reload the event: an approved RSVP can
    /// reveal the address.
    static func toggle(_ event: Event, going: Bool) async throws -> Event {
        if going {
            let _: RsvpStatusResponse = try await APIClient.shared.request(endpoint: .rsvpEvent(id: event.id))
        } else {
            let _: RsvpStatusResponse = try await APIClient.shared.request(endpoint: .cancelRsvp(id: event.id))
        }
        return try await APIClient.shared.request(endpoint: .event(id: event.id))
    }
}
