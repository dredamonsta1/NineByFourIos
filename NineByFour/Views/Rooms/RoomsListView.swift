import SwiftUI

/// Live rooms, from the 🎙 button in the Feed (web: /rooms). Join one to
/// listen, watch, chat and raise a hand, or "Go live" to host your own.
struct RoomsListView: View {
    @State private var rooms: [LiveRoom] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var openRoom: LiveRoom?
    @State private var showCreate = false

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()

            if isLoading && rooms.isEmpty {
                ProgressView().tint(Color.Theme.accent)
            } else if let errorMessage, rooms.isEmpty {
                ErrorStateView(message: errorMessage) { Task { await load() } }
            } else if rooms.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(rooms) { room in
                            Button { openRoom = room } label: { RoomRow(room: room) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
                .refreshable { await load() }
            }
        }
        .navigationTitle("Live rooms")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showCreate = true } label: {
                    Label("Go live", systemImage: "dot.radiowaves.left.and.right")
                        .labelStyle(.titleAndIcon)
                }
                .tint(Color.Theme.contrast)
            }
        }
        .sheet(isPresented: $showCreate) {
            CreateRoomSheet { created in
                showCreate = false
                openRoom = created
            }
            .presentationDetents([.medium])
        }
        .task { await load() }
        .fullScreenCover(item: $openRoom, onDismiss: { Task { await load() } }) { room in
            LiveRoomView(room: room)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "mic.slash")
                .font(.system(size: 36))
                .foregroundStyle(Color.Theme.textSecondary)
            Text("No one's live right now")
                .font(.headline)
                .foregroundStyle(Color.Theme.textPrimary)
            Text("Pull down to check again, or tap Go live to start your own.")
                .font(.footnote)
                .foregroundStyle(Color.Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rooms = try await APIClient.shared.request(endpoint: .liveRooms)
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load live rooms."
        }
    }
}

private struct RoomRow: View {
    let room: LiveRoom

    var body: some View {
        HStack(spacing: 12) {
            LiveChip()
            VStack(alignment: .leading, spacing: 4) {
                Text(room.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.Theme.textPrimary)
                    .lineLimit(2)
                if let host = room.hostUsername {
                    Text("Hosted by \(host)")
                        .font(.caption)
                        .foregroundStyle(Color.Theme.textSecondary)
                }
            }
            Spacer()
            Label("\(room.participantCount ?? 0)", systemImage: "person.2.fill")
                .font(.caption)
                .foregroundStyle(Color.Theme.textSecondary)
                .accessibilityLabel("\(room.participantCount ?? 0) in the room")
        }
        .padding(14)
        .background(Color.Theme.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

struct LiveChip: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(Color.Theme.error).frame(width: 6, height: 6)
            Text("LIVE").font(.caption2.bold())
        }
        .foregroundStyle(Color.Theme.textBright)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.Theme.error.opacity(0.25))
        .clipShape(Capsule())
    }
}

/// "Go live": name the room and start it. You join as the host, with the mic
/// and camera off until you turn them on.
private struct CreateRoomSheet: View {
    let onCreated: (LiveRoom) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var about = ""
    @State private var isCreating = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What's the room about?", text: $title)
                    TextField("Details (optional)", text: $about, axis: .vertical)
                        .lineLimit(2...4)
                } footer: {
                    Text("Everyone on StanBox can find and join live rooms. You start with your mic and camera off.")
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(Color.Theme.error).font(.footnote)
                }
            }
            .navigationTitle("Go live")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isCreating ? "Starting…" : "Start") { Task { await create() } }
                        .disabled(isCreating || CreateRoomBody.make(title: title, description: about) == nil)
                }
            }
        }
    }

    private func create() async {
        guard let body = CreateRoomBody.make(title: title, description: about) else { return }
        isCreating = true
        defer { isCreating = false }
        do {
            let room: LiveRoom = try await APIClient.shared.request(endpoint: .createRoom, body: body)
            onCreated(room)
        } catch let APIError.forbidden(message?) where !message.isEmpty {
            // e.g. a new account: "Add 3 more artists to your Top 20 to post
            // and go live." (Story 48)
            errorMessage = message
        } catch {
            errorMessage = "Couldn't start the room. Check your connection and try again."
        }
    }
}
