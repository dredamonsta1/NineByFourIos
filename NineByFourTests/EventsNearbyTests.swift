import CoreLocation
import Foundation
import Testing
@testable import NineByFour

// Story 63: events near me, the host's address choice, RSVPs, tour dates.

struct EventDecodingTests {
    private func decode(_ json: String) throws -> [Event] {
        try JSONDecoder().decode([Event].self, from: Data(json.utf8))
    }

    @Test func readsTheOldShapeAndATicketmasterDateInOneList() throws {
        // A Ticketmaster date has no poster: user_id null. Up to 1.6 that
        // failed the whole list, so the API only sends them on request.
        let events = try decode(#"""
        [{"event_id":1,"user_id":5,"title":"Show","event_date":"2027-01-15","created_at":"2027-01-01T00:00:00Z","username":"host"},
         {"event_id":2,"user_id":null,"title":"Drake: Tour","event_date":"2027-03-14","created_at":null,"source":"ticketmaster",
          "artist_name":"Drake","ticket_url":"https://www.ticketmaster.com/e/1","lat":40.75,"lng":-73.99,"address_visible":true,
          "address_visibility":"public","is_mine":false,"my_rsvp":null}]
        """#)
        #expect(events.count == 2)
        #expect(events[0].isImported == false)
        #expect(events[1].isImported)
        #expect(events[1].userId == nil)
    }

    @Test func saysWhyAnAddressIsHidden() throws {
        let e = try decode(#"[{"event_id":3,"user_id":5,"title":"Party","event_date":"2027-01-15","address":null,"address_visibility":"approved","address_visible":false,"address_hidden_reason":"rsvp_approval","lat":40.71,"lng":-74.01,"distance_mi":2.5}]"#)[0]
        #expect(e.hiddenAddressNote == "Address shared with approved guests")
        #expect(e.needsApproval)
        #expect(e.distanceMi == 2.5)
    }
}

struct EventDateRangeTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }
    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }
    private func values(_ items: [URLQueryItem]) -> [String] { items.compactMap(\.value) }

    @Test func tonightIsTheViewersToday() {
        #expect(values(EventDateRange.tonight.queryItems(now: date(2027, 1, 13, hour: 23), calendar: calendar)) == ["2027-01-13", "2027-01-13"])
    }

    @Test func thisWeekendIsFridayToSundayOrFromTodayOnAWeekendDay() {
        #expect(values(EventDateRange.weekend.queryItems(now: date(2027, 1, 13), calendar: calendar)) == ["2027-01-15", "2027-01-17"])
        #expect(values(EventDateRange.weekend.queryItems(now: date(2027, 1, 16), calendar: calendar)) == ["2027-01-16", "2027-01-17"])
        #expect(values(EventDateRange.weekend.queryItems(now: date(2027, 1, 17), calendar: calendar)) == ["2027-01-17", "2027-01-17"])
        #expect(EventDateRange.any.queryItems().isEmpty)
    }
}

struct EventEndpointTests {
    @Test func matchTheAPI() {
        #expect(APIEndpoint.eventsNearby.path == "/events/nearby")
        #expect(APIEndpoint.event(id: 7).path == "/events/7")
        #expect(APIEndpoint.rsvpEvent(id: 7).method == .POST)
        #expect(APIEndpoint.cancelRsvp(id: 7).method == .DELETE)
        #expect(APIEndpoint.cancelRsvp(id: 7).path == "/events/7/rsvp")
        #expect(APIEndpoint.eventRsvps(id: 7).path == "/events/7/rsvps")
        #expect(APIEndpoint.decideRsvp(eventId: 7, userId: 9).path == "/events/7/rsvps/9")
        #expect(APIEndpoint.decideRsvp(eventId: 7, userId: 9).method == .PATCH)
    }

    @Test func nearMeWorksSignedOutButSendsTheTokenWhenThereIsOne() {
        #expect(APIEndpoint.eventsNearby.requiresAuth == false)
        #expect(APIEndpoint.eventsNearby.attachesAuthWhenAvailable)
        #expect(APIEndpoint.event(id: 1).attachesAuthWhenAvailable)
    }
}

struct LocationPromptTests {
    @Test func explainsLocationIsOnlyForNearMe() {
        let text = Bundle.main.infoDictionary?["NSLocationWhenInUseUsageDescription"] as? String
        #expect(text?.contains("Near me") == true)
    }
}

private struct FakeLocation: LocationProviding {
    var result: Result<CLLocationCoordinate2D, LocationError>
    func currentCoordinate() async throws -> CLLocationCoordinate2D { try result.get() }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct NearbyEventsViewModelTests {
        private static let body = #"{"radius_mi":25,"center":{"lat":40.71,"lng":-74.01},"events":[{"event_id":7,"user_id":5,"title":"Rooftop","event_date":"2027-01-15","distance_mi":0.4,"address":"12 Main St","address_visible":true,"address_visibility":"public","source":"stanbox","is_mine":false}]}"#

        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        private func query() -> [String: String] {
            let url = StubURLProtocol.requests.last?.url
            let items = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
            return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        }

        @Test func roundsThePhonesLocationToAboutAKilometreBeforeSendingIt() async {
            StubURLProtocol.stub("GET", "/events/nearby", body: Self.body)
            let vm = NearbyEventsViewModel(location: FakeLocation(result: .success(.init(latitude: 40.712776, longitude: -74.005974))))

            await vm.searchHere()

            #expect(query() == ["lat": "40.71", "lng": "-74.01"])
            #expect(vm.status == .ready)
            #expect(vm.events.map(\.title) == ["Rooftop"])
        }

        @Test func offersATypedPlaceWhenLocationIsOff() async {
            let vm = NearbyEventsViewModel(location: FakeLocation(result: .failure(.denied)))
            await vm.searchHere()
            #expect(vm.status == .denied)
            #expect(StubURLProtocol.calls.isEmpty)

            StubURLProtocol.stub("GET", "/events/nearby", body: Self.body)
            vm.place = "  Brooklyn, NY "
            await vm.searchPlace()
            #expect(query() == ["place": "Brooklyn, NY"])
        }

        @Test func rerunsTheSameSearchForTonight() async {
            StubURLProtocol.stub("GET", "/events/nearby", body: Self.body)
            let vm = NearbyEventsViewModel(location: FakeLocation(result: .failure(.denied)))
            vm.place = "10001"
            await vm.searchPlace()

            await vm.setWhen(.tonight)

            let q = query()
            #expect(q["place"] == "10001")
            #expect(q["from"] != nil && q["from"] == q["to"])
        }

        @Test func saysWhenAPlaceCantBeFound() async {
            StubURLProtocol.stub("GET", "/events/nearby", status: 404, body: #"{"message":"Couldn't find that place."}"#)
            let vm = NearbyEventsViewModel(location: FakeLocation(result: .failure(.denied)))
            vm.place = "Nowhere"
            await vm.searchPlace()
            #expect(vm.status == .notFound)
        }

        @Test func anRsvpReloadsTheEventAndKeepsItsDistance() async throws {
            StubURLProtocol.stub("GET", "/events/nearby", body: Self.body)
            StubURLProtocol.stub("POST", "/events/7/rsvp", status: 201, body: #"{"status":"approved"}"#)
            StubURLProtocol.stub("GET", "/events/7", body: #"{"event_id":7,"user_id":5,"title":"Rooftop","event_date":"2027-01-15","my_rsvp":"approved","address":"12 Main St"}"#)
            let vm = NearbyEventsViewModel(location: FakeLocation(result: .success(.init(latitude: 40.7, longitude: -74))))
            await vm.searchHere()

            let updated = try await EventRsvpActions.toggle(vm.events[0], going: true)
            vm.replace(updated)

            #expect(StubURLProtocol.calls.suffix(2) == ["POST /events/7/rsvp", "GET /events/7"])
            #expect(vm.events[0].myRsvp == "approved")
            #expect(vm.events[0].distanceMi == 0.4)
        }
    }

    @MainActor
    @Suite(.serialized)
    struct EventsListTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        @Test func asksForImportedTourDatesAndSaysIfAPostMadeTheMap() async {
            StubURLProtocol.stub("GET", "/events", body: "[]")
            StubURLProtocol.stub("POST", "/events", status: 201, body: #"{"event_id":1,"title":"x","event_date":"2027-01-15","nearby":"not_eligible"}"#)
            let vm = EventsViewModel()

            await vm.loadEvents()
            let url = StubURLProtocol.requests.first?.url
            #expect(url?.query == "include=imported")

            vm.newTitle = "House party"
            vm.newAddress = "1 Elm St"
            vm.newVisibility = "approved"
            #expect(await vm.createEvent())
            let post = StubURLProtocol.requests.first { $0.httpMethod == "POST" }
            let sent = (post?.httpBody ?? post?.httpBodyStream.map { stream -> Data in
                stream.open(); defer { stream.close() }
                var data = Data(); var buf = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: buf.count); if n <= 0 { break }; data.append(buf, count: n) }
                return data
            }).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            #expect(sent["address"] as? String == "1 Elm St")
            #expect(sent["address_visibility"] as? String == "approved")
            #expect(vm.postedNote?.contains("verified artists and approved hosts") == true)
        }
    }
}
