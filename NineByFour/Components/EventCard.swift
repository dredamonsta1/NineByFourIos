import SwiftUI

/// One event. Story 63 adds the distance, the address rules (the host picks
/// who sees it), RSVPs, tickets, and the host's RSVP list.
struct EventCard: View {
    let event: Event
    let currentUserId: Int?
    var onDelete: (() -> Void)?
    /// After an RSVP changes, with the reloaded event.
    var onChange: ((Event) -> Void)?

    @Environment(\.openURL) private var openURL
    @State private var busy = false
    @State private var rsvpError: String?
    @State private var showRsvps = false
    @State private var showReport = false

    private var isMine: Bool {
        event.isMine ?? (event.userId != nil && event.userId == currentUserId)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let flyerUrl = event.flyerUrl {
                CachedAsyncImage(url: flyerUrl.fullImageURL, cornerRadius: 12)
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipped()
                    .padding(.bottom, -12)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(event.title)
                        .font(.headline)
                        .foregroundStyle(Color.Theme.textBright)
                    Spacer()
                    if let miles = event.distanceMi {
                        Text("\(miles.formatted(.number.precision(.fractionLength(0...1)))) mi away")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.Theme.contrast)
                    }
                    if currentUserId != nil && !isMine {
                        Menu {
                            Button(role: .destructive) { showReport = true } label: {
                                Label("Report this event", systemImage: "flag")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.caption)
                                .foregroundStyle(Color.Theme.textSecondary)
                                .frame(width: 28, height: 22)
                        }
                        .accessibilityLabel("More options for this event")
                    }
                    if isMine && !event.isImported {
                        Button {
                            onDelete?()
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(Color.Theme.error)
                        }
                        .accessibilityLabel("Delete event")
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.caption)
                        .foregroundStyle(Color.Theme.accent)
                    Text(formattedDate)
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textPrimary)
                    if let time = formattedTime {
                        Text("·").foregroundStyle(Color.Theme.textSecondary)
                        Text(time)
                            .font(.subheadline)
                            .foregroundStyle(Color.Theme.textPrimary)
                    }
                }

                let place = [event.venue, event.city].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: ", ")
                if !place.isEmpty {
                    Label(place, systemImage: "building.2")
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textSecondary)
                }

                if let address = event.address, !address.isEmpty {
                    Label(address, systemImage: "mappin.circle")
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textPrimary)
                } else if let note = event.hiddenAddressNote {
                    Label(note, systemImage: "lock")
                        .font(.subheadline.italic())
                        .foregroundStyle(Color.Theme.textSecondary)
                }

                if event.isImported, let artist = event.artistName {
                    Text(artist)
                        .font(.caption)
                        .foregroundStyle(Color.Theme.textSecondary)
                } else if let username = event.username {
                    Text("by \(username)")
                        .font(.caption)
                        .foregroundStyle(Color.Theme.textSecondary)
                }

                actions
                if let rsvpError {
                    Text(rsvpError).font(.caption).foregroundStyle(Color.Theme.error)
                }
            }
            .padding(14)
        }
        .background(Color.Theme.bgCard)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.Theme.borderDefault, lineWidth: 1)
        )
        .sheet(isPresented: $showRsvps) {
            EventRsvpsView(event: event)
        }
        .sheet(isPresented: $showReport) {
            // The server looks up the host from the event; it ignores what we send.
            ReportSheet(targetType: "event", targetId: event.id, reportedUserId: event.userId, preview: event.title)
        }
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 12) {
            if event.isImported {
                if let link = event.ticketUrl, let url = URL(string: link) {
                    pill("Tickets on Ticketmaster", systemImage: "arrow.up.right") { openURL(url) }
                }
            } else if isMine {
                Button("RSVPs") { showRsvps = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.Theme.accentLight)
            } else if currentUserId != nil {
                rsvpControl
                if let link = event.ticketUrl, let url = URL(string: link) {
                    Button("Tickets") { openURL(url) }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.Theme.accentLight)
                }
            } else {
                Text("Sign in to RSVP")
                    .font(.caption)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var rsvpControl: some View {
        switch event.myRsvp {
        case "pending":
            Text("Requested, waiting for the host")
                .font(.caption)
                .foregroundStyle(Color.Theme.textSecondary)
            Button("Cancel") { rsvp(going: false) }
                .font(.caption.weight(.semibold))
                .disabled(busy)
        case "approved":
            Text("You're going ✓")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.Theme.contrast)
            Button("Cancel") { rsvp(going: false) }
                .font(.caption.weight(.semibold))
                .disabled(busy)
        case "declined":
            Text("The host didn't approve this RSVP")
                .font(.caption)
                .foregroundStyle(Color.Theme.textSecondary)
        default:
            pill(event.needsApproval ? "Request to come" : "RSVP", systemImage: nil) { rsvp(going: true) }
                .disabled(busy)
        }
    }

    private func pill(_ title: String, systemImage: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                if let systemImage { Image(systemName: systemImage) }
            }
            .font(.caption.weight(.bold))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.Theme.contrast)
            .foregroundStyle(Color.Theme.bgBase)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func rsvp(going: Bool) {
        busy = true
        rsvpError = nil
        Task {
            do {
                let updated = try await EventRsvpActions.toggle(event, going: going)
                onChange?(updated)
            } catch {
                rsvpError = "Couldn't update your RSVP."
            }
            busy = false
        }
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if let date = formatter.date(from: String(event.eventDate.prefix(10))) {
            return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
        }
        return event.eventDate
    }

    private var formattedTime: String? {
        guard let time = event.eventTime, !time.isEmpty else { return nil }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = time.count > 5 ? "HH:mm:ss" : "HH:mm"
        guard let date = parser.date(from: time) else { return time }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// The host's RSVP list: approve or decline each person. Approved guests see
/// the address when it's kept for approved guests.
struct EventRsvpsView: View {
    let event: Event
    @Environment(\.dismiss) private var dismiss
    @State private var rsvps: [EventRsvp]?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.Theme.bgBase.ignoresSafeArea()
                Group {
                    if let error {
                        Text(error).foregroundStyle(Color.Theme.error)
                    } else if let rsvps {
                        if rsvps.isEmpty {
                            Text("No RSVPs yet.").foregroundStyle(Color.Theme.textSecondary)
                        } else {
                            List(rsvps) { r in
                                HStack {
                                    Text(r.username).foregroundStyle(Color.Theme.textBright)
                                    Spacer()
                                    if r.status == "pending" {
                                        Button("Approve") { decide(r, "approved") }
                                            .buttonStyle(.borderedProminent)
                                            .tint(Color.Theme.contrast)
                                            .foregroundStyle(Color.Theme.bgBase)
                                        Button("Decline") { decide(r, "declined") }
                                            .buttonStyle(.bordered)
                                    } else {
                                        Text(r.status == "approved" ? "Approved" : "Declined")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(r.status == "approved" ? Color.Theme.contrast : Color.Theme.textSecondary)
                                    }
                                }
                                .listRowBackground(Color.Theme.bgCard)
                            }
                            .scrollContentBackground(.hidden)
                        }
                    } else {
                        ProgressView().tint(Color.Theme.accent)
                    }
                }
            }
            .navigationTitle("RSVPs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task {
            do {
                rsvps = try await APIClient.shared.request(endpoint: .eventRsvps(id: event.id))
            } catch {
                self.error = "Couldn't load RSVPs."
            }
        }
    }

    private func decide(_ rsvp: EventRsvp, _ status: String) {
        Task {
            do {
                let _: RsvpStatusResponse = try await APIClient.shared.request(
                    endpoint: .decideRsvp(eventId: event.id, userId: rsvp.userId),
                    body: ["status": status]
                )
                if let i = rsvps?.firstIndex(where: { $0.userId == rsvp.userId }) {
                    rsvps?[i].status = status
                }
            } catch {
                self.error = "Couldn't save that. Try again."
            }
        }
    }
}
