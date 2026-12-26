import MapKit
import SwiftUI

/// "Near me" (Story 63): events within 25 miles, as a list or on a map.
struct NearbyEventsView: View {
    @Bindable var viewModel: NearbyEventsViewModel
    let currentUserId: Int?

    @State private var showMap = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                finder
                Text("Your location is only used for this search and is never saved.")
                    .font(.caption2)
                    .foregroundStyle(Color.Theme.textSecondary)

                switch viewModel.status {
                case .denied:
                    notice("Location is off for StanBox. Type a city or ZIP instead, or turn it on in Settings.")
                case .failed(let message):
                    notice(message)
                case .notFound:
                    notice("Couldn't find that place. Try a city and state, or a ZIP.")
                default:
                    EmptyView()
                }

                if viewModel.hasSearched {
                    toolbar
                    results
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private var finder: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Task { await viewModel.searchHere() }
            } label: {
                Label(viewModel.status == .locating ? "Finding you…" : "Use my location", systemImage: "location.fill")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.Theme.contrast)
                    .foregroundStyle(Color.Theme.bgBase)
                    .clipShape(Capsule())
            }
            .disabled(viewModel.status == .locating)

            HStack(spacing: 8) {
                TextField("City or ZIP", text: $viewModel.place)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.search)
                    .onSubmit { Task { await viewModel.searchPlace() } }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.Theme.bgInput)
                    .clipShape(Capsule())
                    .foregroundStyle(Color.Theme.textPrimary)
                Button("Search") { Task { await viewModel.searchPlace() } }
                    .font(.subheadline.weight(.semibold))
                    .disabled(viewModel.place.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var toolbar: some View {
        HStack {
            ForEach(EventDateRange.allCases) { range in
                chip(range.label, on: viewModel.when == range) {
                    Task { await viewModel.setWhen(range) }
                }
            }
            Spacer()
            chip(showMap ? "List" : "Map", on: false) { showMap.toggle() }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var results: some View {
        if viewModel.status == .loading {
            ProgressView().tint(Color.Theme.accent).frame(maxWidth: .infinity).padding(.top, 20)
        } else if viewModel.status == .ready {
            let count = viewModel.events.count
            Text(count == 0 ? "Nothing within 25 miles yet." : "\(count) \(count == 1 ? "event" : "events") within 25 miles")
                .font(.footnote)
                .foregroundStyle(Color.Theme.textSecondary)
            if showMap, let center = viewModel.center {
                EventsMapView(center: center, radiusMi: viewModel.radiusMi, events: viewModel.events)
                    .frame(height: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(viewModel.events) { event in
                        EventCard(event: event, currentUserId: currentUserId, onChange: { updated in
                            viewModel.replace(updated)
                        })
                    }
                }
            }
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(on ? Color.Theme.accent.opacity(0.25) : Color.clear)
                .foregroundStyle(on ? Color.Theme.textBright : Color.Theme.textSecondary)
                .overlay(Capsule().stroke(on ? Color.Theme.accent : Color.Theme.borderDefault, lineWidth: 1))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.Theme.textSecondary)
    }
}

/// The map. Events whose address is hidden from this viewer come with a
/// position rounded to ~1 km, so they're drawn as a shaded area, not a pin.
struct EventsMapView: View {
    let center: NearbyEventsResponse.Center
    let radiusMi: Double
    let events: [Event]

    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position) {
            MapCircle(center: CLLocationCoordinate2D(latitude: center.lat, longitude: center.lng),
                      radius: radiusMi * 1609.34)
                .foregroundStyle(Color.Theme.accent.opacity(0.05))
                .stroke(Color.Theme.accent.opacity(0.5), lineWidth: 1)
            ForEach(events.filter { $0.lat != nil && $0.lng != nil }) { event in
                let coordinate = CLLocationCoordinate2D(latitude: event.lat!, longitude: event.lng!)
                if event.addressVisible == false {
                    MapCircle(center: coordinate, radius: 700)
                        .foregroundStyle(Color.Theme.contrast.opacity(0.2))
                        .stroke(Color.Theme.contrast, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    Annotation(event.title, coordinate: coordinate) { Color.clear.frame(width: 1, height: 1) }
                } else {
                    Marker(event.title, systemImage: "music.note", coordinate: coordinate)
                        .tint(Color.Theme.contrast)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .onAppear {
            position = .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: center.lat, longitude: center.lng),
                latitudinalMeters: min(radiusMi, 15) * 1609.34 * 2,
                longitudinalMeters: min(radiusMi, 15) * 1609.34 * 2
            ))
        }
        .accessibilityLabel("Map of events near you")
    }
}
