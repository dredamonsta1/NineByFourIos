import CoreLocation
import Foundation

/// Where the phone is, once, for "Near me" (Story 63).
///
/// Asks for "while using" permission only when the viewer taps the button,
/// and only to about a kilometre: the search rounds to that anyway, and it's
/// all an events search needs. Nothing here is stored or sent anywhere but
/// that one search.
protocol LocationProviding: Sendable {
    func currentCoordinate() async throws -> CLLocationCoordinate2D
}

enum LocationError: Error, Equatable {
    case denied
    case unavailable
}

@MainActor
final class OneShotLocation: NSObject, CLLocationManagerDelegate, LocationProviding {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D, Error>?
    private var waitingForPermission = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func currentCoordinate() async throws -> CLLocationCoordinate2D {
        // One request at a time; a second tap waits for nothing new.
        continuation?.resume(throwing: LocationError.unavailable)
        return try await withCheckedThrowingContinuation { cont in
            continuation = cont
            switch manager.authorizationStatus {
            case .notDetermined:
                waitingForPermission = true
                manager.requestWhenInUseAuthorization()
            case .denied, .restricted:
                finish(.failure(LocationError.denied))
            default:
                manager.requestLocation()
            }
        }
    }

    private func finish(_ result: Result<CLLocationCoordinate2D, Error>) {
        guard let cont = continuation else { return }
        continuation = nil
        cont.resume(with: result)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard waitingForPermission, status != .notDetermined else { return }
            waitingForPermission = false
            if status == .denied || status == .restricted {
                finish(.failure(LocationError.denied))
            } else {
                self.manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        Task { @MainActor in finish(.success(coordinate)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in finish(.failure(denied ? LocationError.denied : LocationError.unavailable)) }
    }
}
