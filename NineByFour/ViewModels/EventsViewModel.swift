import Foundation
import Observation

@Observable
final class EventsViewModel {
    var events: [Event] = []
    var isLoading = false
    var errorMessage: String?

    // Create event state
    var newTitle = ""
    var newDate = Date()
    var newTime = ""
    var newVenue = ""
    var newCity = ""
    // Story 63
    var newAddress = ""
    var newVisibility = "public"
    var newTicketUrl = ""
    var isCreating = false
    /// After posting: whether the event made the Near me map.
    var postedNote: String?

    @MainActor
    func loadEvents() async {
        isLoading = true
        errorMessage = nil

        do {
            // include=imported adds Ticketmaster tour dates (no poster).
            events = try await APIClient.shared.request(
                endpoint: .events,
                queryItems: [URLQueryItem(name: "include", value: "imported")]
            )
        } catch let error as APIError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "Failed to load events."
        }

        isLoading = false
    }

    @MainActor
    func createEvent() async -> Bool {
        guard !newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }

        isCreating = true
        defer { isCreating = false }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        do {
            let body = CreateEventBody(
                title: newTitle,
                eventDate: formatter.string(from: newDate),
                eventTime: newTime.isEmpty ? nil : newTime,
                venue: newVenue.isEmpty ? nil : newVenue,
                city: newCity.isEmpty ? nil : newCity,
                address: newAddress.trimmingCharacters(in: .whitespaces).isEmpty ? nil : newAddress,
                addressVisibility: newVisibility,
                ticketUrl: newTicketUrl.trimmingCharacters(in: .whitespaces).isEmpty ? nil : newTicketUrl
            )
            let created: CreatedEventResponse = try await APIClient.shared.request(endpoint: .createEvent, body: body)
            postedNote = Self.nearbyNote(created.nearby)
            newTitle = ""
            newDate = Date()
            newTime = ""
            newVenue = ""
            newCity = ""
            newAddress = ""
            newVisibility = "public"
            newTicketUrl = ""
            await loadEvents()
            return true
        } catch let APIError.httpError(_, message) where !message.isEmpty {
            errorMessage = message
            return false
        } catch {
            errorMessage = "Failed to create event."
            return false
        }
    }

    static func nearbyNote(_ nearby: String?) -> String? {
        switch nearby {
        case "listed": return "Posted. It's on the Near me map."
        case "address_not_found": return "Posted, but we couldn't find that address on the map, so it won't show in Near me."
        case "no_address": return "Posted. Add an address next time to show up in Near me."
        case "not_eligible": return "Posted. Near me only shows events from verified artists and approved hosts."
        default: return nil
        }
    }

    /// After an RSVP reloads an event.
    func replace(_ event: Event) {
        if let i = events.firstIndex(where: { $0.id == event.id }) { events[i] = event }
    }

    @MainActor
    func deleteEvent(id: Int) async {
        do {
            try await APIClient.shared.requestVoid(endpoint: .deleteEvent(id: id))
            events.removeAll { $0.id == id }
        } catch {
            errorMessage = "Failed to delete event."
        }
    }
}

private struct CreateEventBody: Encodable {
    let title: String
    let eventDate: String
    let eventTime: String?
    let venue: String?
    let city: String?
    let address: String?
    let addressVisibility: String
    let ticketUrl: String?

    enum CodingKeys: String, CodingKey {
        case title
        case eventDate = "event_date"
        case eventTime = "event_time"
        case venue
        case city
        case address
        case addressVisibility = "address_visibility"
        case ticketUrl = "ticket_url"
    }
}
