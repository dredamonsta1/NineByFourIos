import SwiftUI

/// Where a group in the Messages list leads.
struct GroupRoute: Hashable {
    let id: Int
    var name: String
}

// MARK: - List row

struct GroupRow: View {
    let group: ChatGroup

    var body: some View {
        HStack(spacing: 12) {
            Text(String(group.name.prefix(1)).uppercased())
                .font(.headline)
                .foregroundStyle(Color.Theme.onColor)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.Theme.accent))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(group.name)
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.Theme.textPrimary)
                        .lineLimit(1)
                    if group.muted {
                        Image(systemName: "bell.slash.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.Theme.textSecondary)
                            .accessibilityLabel("Muted")
                    }
                    Spacer()
                    if let at = group.lastMessageAt {
                        Text(at.toDate()?.relativeString() ?? "")
                            .font(.caption2)
                            .foregroundStyle(Color.Theme.textSecondary)
                    }
                }
                HStack {
                    Text(group.previewLine)
                        .font(.caption)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .lineLimit(1)
                    Spacer()
                    if group.unreadCount > 0 {
                        Text("\(group.unreadCount)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.Theme.accent))
                    }
                }
                Text(group.memberLine)
                    .font(.caption2)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .background(Color.Theme.bgCard)
        .cornerRadius(12)
        .accessibilityElement(children: .combine)
        .accessibilityHint(group.unreadCount > 0 ? "\(group.unreadCount) unread" : "")
    }
}

// MARK: - Chat

/// An album or artist someone shared; opens the artist.
struct ShareCardView: View {
    let share: ShareCard
    var onOpen: (Int) -> Void

    var body: some View {
        Button { onOpen(share.artistId) } label: {
            HStack(spacing: 10) {
                CachedAsyncImage(url: share.imageUrl?.fullImageURL, cornerRadius: 6)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(share.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.Theme.textPrimary)
                        .lineLimit(1)
                    if let sub = share.subtitle {
                        Text(sub)
                            .font(.caption)
                            .foregroundStyle(Color.Theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(Color.black.opacity(0.25))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the artist")
    }
}

struct GroupMessageRow: View {
    let message: GroupMessage
    let isSent: Bool
    var onOpenArtist: (Int) -> Void
    /// A player track for this message's track (Story 67).
    var onPlayTrack: (GroupMessage) async throws -> NowPlayingTrack = { _ in throw GroupTrackError("Couldn't play this track.") }
    /// Set on your own track.
    var onTakeDown: (() async throws -> Void)?
    /// Report and Block, on other people's messages.
    var onReport: ((GroupMessage) -> Void)?
    var onBlock: ((GroupMessage) -> Void)?

    var body: some View {
        if message.isSystem {
            Text(message.content)
                .font(.caption)
                .foregroundStyle(Color.Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
        } else {
            HStack {
                if isSent { Spacer(minLength: 60) }
                VStack(alignment: isSent ? .trailing : .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 4) {
                        if !isSent {
                            Text(message.senderUsername ?? "Someone")
                                .font(.caption.bold())
                                .foregroundStyle(Color.Theme.accentLight)
                        }
                        if message.isTrack, let track = message.track {
                            GroupTrackCard(
                                message: message, track: track, isSent: isSent,
                                onPlay: { try await onPlayTrack(message) },
                                onTakeDown: isSent ? onTakeDown : nil
                            )
                        } else if !message.content.isEmpty {
                            Text(message.content)
                                .font(.body)
                                .foregroundStyle(isSent ? .white : Color.Theme.textPrimary)
                        }
                        if let share = message.share {
                            ShareCardView(share: share, onOpen: onOpenArtist)
                                .frame(maxWidth: 240)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(isSent ? Color.Theme.accent : Color.Theme.bgCardElevated)
                    .cornerRadius(16)
                    .contextMenu {
                        if !isSent, message.senderId != nil, let onReport, let onBlock {
                            Button { onReport(message) } label: {
                                Label(message.isTrack ? "Report track" : "Report message", systemImage: "flag")
                            }
                            Button(role: .destructive) { onBlock(message) } label: {
                                Label("Block \(message.senderUsername ?? "them")", systemImage: "hand.raised")
                            }
                        }
                    }

                    Text(message.createdAt.toDate()?.relativeString() ?? "")
                        .font(.caption2)
                        .foregroundStyle(Color.Theme.textSecondary)
                }
                if !isSent { Spacer(minLength: 60) }
            }
        }
    }
}

struct GroupChatView: View {
    let route: GroupRoute
    var onLeft: () -> Void = {}
    /// Runs after the chat is marked read, so the badges can catch up.
    var onRead: () -> Void = {}
    @Environment(AuthManager.self) private var authManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: GroupChatViewModel
    @State private var showDetails = false
    @State private var showShare = false
    @State private var showTrackUpload = false
    @State private var reporting: GroupMessage?
    @State private var blocking: GroupMessage?
    @State private var artistId: Int?

    init(route: GroupRoute, onLeft: @escaping () -> Void = {}, onRead: @escaping () -> Void = {}) {
        self.route = route
        self.onLeft = onLeft
        self.onRead = onRead
        _viewModel = State(initialValue: GroupChatViewModel(groupId: route.id))
    }

    private var canSend: Bool {
        !viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.isSending
    }

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()
            VStack(spacing: 0) {
                if viewModel.isLoading {
                    LoadingStateView()
                } else if let error = viewModel.errorMessage {
                    ErrorStateView(message: error) { Task { await viewModel.loadLatest() } }
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                if viewModel.hasMore {
                                    Button("Load earlier messages") { Task { await viewModel.loadOlder() } }
                                        .font(.caption)
                                        .foregroundStyle(Color.Theme.accent)
                                        .padding(.top, 8)
                                }
                                ForEach(viewModel.messages) { m in
                                    GroupMessageRow(
                                        message: m,
                                        isSent: m.senderId == authManager.currentUser?.id,
                                        onOpenArtist: { artistId = $0 },
                                        onPlayTrack: { try await viewModel.nowPlaying($0) },
                                        onTakeDown: { try await viewModel.takeDownTrack() },
                                        onReport: { reporting = $0 },
                                        onBlock: { blocking = $0 }
                                    )
                                    .id(m.id)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                        .onChange(of: viewModel.messages.last?.id) {
                            if let last = viewModel.messages.last?.id {
                                withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                            }
                        }
                    }
                }

                if let sendError = viewModel.sendError {
                    Text(sendError)
                        .font(.caption)
                        .foregroundStyle(Color.Theme.error)
                        .padding(.top, 6)
                }
                Divider().background(Color.Theme.borderDefault)
                HStack(spacing: 10) {
                    Button { showShare = true } label: {
                        Image(systemName: "music.note")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.Theme.accentLight)
                            .frame(width: 36, height: 36)
                            .background(Circle().stroke(Color.Theme.borderDefault, lineWidth: 1))
                    }
                    .accessibilityLabel("Share music")
                    TextField("Message...", text: $viewModel.newMessageText, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(Color.Theme.bgInput)
                        .cornerRadius(20)
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.Theme.borderDefault, lineWidth: 1))
                        .foregroundStyle(Color.Theme.textPrimary)
                        .onChange(of: viewModel.newMessageText) { _, text in
                            if text.count > GroupLimits.contentMax {
                                viewModel.newMessageText = String(text.prefix(GroupLimits.contentMax))
                            }
                        }
                    Button {
                        Task { await viewModel.send() }
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(canSend ? Color.Theme.accent : Color.Theme.textSecondary)
                    }
                    .disabled(!canSend)
                    .accessibilityLabel("Send")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.Theme.bgSurface)
            }
        }
        .navigationTitle(viewModel.name ?? route.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showDetails = true } label: { Image(systemName: "info.circle") }
                    .accessibilityLabel("Group details")
            }
        }
        .sheet(isPresented: $showShare) {
            SharePickerView(
                onPick: { type, id in await viewModel.share(type: type, id: id) },
                ownTrackTitle: viewModel.myTrack(userId: authManager.currentUser?.id)?.track?.title,
                onOwnTrack: authManager.currentUser?.isVerifiedArtist == true ? { showTrackUpload = true } : nil
            )
        }
        .sheet(isPresented: $showTrackUpload) {
            TrackUploadView(current: viewModel.myTrack(userId: authManager.currentUser?.id)?.track?.title) { data, name, title in
                try await viewModel.shareTrack(data: data, fileName: name, title: title)
            }
        }
        .sheet(item: $reporting) { m in
            ReportSheet(targetType: "group_message", targetId: m.id, reportedUserId: m.senderId,
                        preview: m.track?.title ?? m.content)
        }
        .confirmationDialog(
            "Block \(blocking?.senderUsername ?? "this user")?",
            isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }),
            titleVisibility: .visible
        ) {
            Button("Block", role: .destructive) {
                guard let id = blocking?.senderId else { return }
                Task {
                    try? await APIClient.shared.requestVoid(endpoint: .blockUser(userId: id))
                    // Their messages are hidden from now on; reload so they go at once.
                    viewModel.messages = []
                    await viewModel.loadLatest()
                }
            }
        } message: {
            Text("You won't see each other's messages in groups you share.")
        }
        .navigationDestination(isPresented: $showDetails) {
            GroupDetailsView(groupId: route.id, onLeft: onLeft)
        }
        .sheet(item: Binding(
            get: { artistId.map { ArtistSheetRoute(artistId: $0) } },
            set: { artistId = $0?.artistId }
        )) { ArtistDetailSheet(artistId: $0.artistId) }
        // New messages every 5 seconds while this is on screen and the app is open.
        .task(id: scenePhase == .active) {
            if viewModel.name == nil { await viewModel.loadName() }
            if await viewModel.loadLatest() { onRead() }
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(GroupChatViewModel.pollSeconds))
                guard !Task.isCancelled else { break }
                if await viewModel.loadLatest() { onRead() }
            }
        }
    }
}

private struct ArtistSheetRoute: Identifiable {
    let artistId: Int
    var id: Int { artistId }
}

// MARK: - People picker

/// Toggles for the people you follow who follow you back, minus `exclude`.
struct PeoplePicker: View {
    let people: [FollowUser]?
    let loadFailed: Bool
    var exclude: Set<Int> = []
    let max: Int
    @Binding var selected: Set<Int>

    var body: some View {
        if loadFailed {
            Text("Couldn't load the people you follow.").foregroundStyle(Color.Theme.textSecondary)
        } else if let people {
            let choices = people.filter { !exclude.contains($0.userId) }
            if choices.isEmpty {
                Text(people.isEmpty
                     ? "You can add people you follow who follow you back. Nobody yet."
                     : "Everyone you can add is already here.")
                    .foregroundStyle(Color.Theme.textSecondary)
            } else {
                ForEach(choices) { p in
                    let on = selected.contains(p.userId)
                    Button {
                        if on { selected.remove(p.userId) } else if selected.count < max { selected.insert(p.userId) }
                    } label: {
                        HStack {
                            Text(p.username).foregroundStyle(Color.Theme.textPrimary)
                            Spacer()
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? Color.Theme.accent : Color.Theme.textSecondary)
                        }
                    }
                    .disabled(!on && selected.count >= max)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        } else {
            ProgressView()
        }
    }
}

// MARK: - New group

struct NewGroupView: View {
    var onCreated: (GroupDetail) -> Void
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = NewGroupViewModel()

    var body: some View {
        NavigationStack {
            Form {
                Section("Group name") {
                    TextField("Late night listening", text: $viewModel.name)
                        .onChange(of: viewModel.name) { _, n in
                            if n.count > GroupLimits.nameMax { viewModel.name = String(n.prefix(GroupLimits.nameMax)) }
                        }
                }
                Section {
                    PeoplePicker(
                        people: viewModel.people,
                        loadFailed: viewModel.loadFailed,
                        max: GroupLimits.maxMembers - 1,
                        selected: $viewModel.selected
                    )
                } header: {
                    Text("People you follow who follow you back (\(viewModel.selected.count)/\(GroupLimits.maxMembers - 1))")
                }
                if let error = viewModel.errorMessage {
                    Section { Text(error).foregroundStyle(Color.Theme.error) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.Theme.bgBase)
            .navigationTitle("New group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(viewModel.isSaving ? "Starting…" : "Start") {
                        Task {
                            if let g = await viewModel.create() {
                                dismiss()
                                onCreated(g)
                            }
                        }
                    }
                    .disabled(!viewModel.canCreate)
                }
            }
            .task {
                if let id = authManager.currentUser?.id { await viewModel.loadPeople(userId: id) }
            }
        }
    }
}

// MARK: - Details

struct GroupDetailsView: View {
    let groupId: Int
    var onLeft: () -> Void
    @Environment(AuthManager.self) private var authManager
    @State private var viewModel: GroupDetailsViewModel
    @State private var name = ""
    @State private var showAdd = false
    @State private var confirmLeave = false

    init(groupId: Int, onLeft: @escaping () -> Void) {
        self.groupId = groupId
        self.onLeft = onLeft
        _viewModel = State(initialValue: GroupDetailsViewModel(groupId: groupId))
    }

    private var me: Int? { authManager.currentUser?.id }

    var body: some View {
        Form {
            if let d = viewModel.detail {
                let owner = viewModel.isOwner(me)
                Section("Group name") {
                    if owner {
                        HStack {
                            TextField("Group name", text: $name)
                            Button("Save") { Task { await viewModel.rename(name) } }
                                .disabled(viewModel.isBusy || name.trimmingCharacters(in: .whitespaces).isEmpty
                                          || name.trimmingCharacters(in: .whitespaces) == d.name)
                        }
                    } else {
                        Text(d.name).foregroundStyle(Color.Theme.textPrimary)
                    }
                }
                Section("\(d.members.count) \(d.members.count == 1 ? "person" : "people")") {
                    ForEach(d.members) { m in
                        HStack {
                            Text(m.username + (m.userId == me ? " (you)" : ""))
                                .foregroundStyle(Color.Theme.textPrimary)
                            if m.userId == d.ownerId {
                                Text("owner").font(.caption).foregroundStyle(Color.Theme.accentLight)
                            }
                            Spacer()
                        }
                        .swipeActions {
                            if owner && m.userId != me {
                                Button("Remove", role: .destructive) { Task { await viewModel.remove(m.userId) } }
                            }
                        }
                    }
                    if owner && viewModel.room > 0 {
                        Button("Add people") { showAdd = true }
                    }
                }
                Section {
                    Button(d.muted ? "Unmute notifications" : "Mute notifications") {
                        Task { await viewModel.toggleMute() }
                    }
                    Button("Leave group", role: .destructive) { confirmLeave = true }
                } footer: {
                    if owner { Text("Swipe a member to remove them.") }
                }
                if let error = viewModel.errorMessage {
                    Section { Text(error).foregroundStyle(Color.Theme.error) }
                }
            } else if let error = viewModel.errorMessage {
                Text(error).foregroundStyle(Color.Theme.textSecondary)
            } else {
                ProgressView()
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.Theme.bgBase)
        .disabled(viewModel.isBusy)
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Leave this group?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave group", role: .destructive) {
                Task {
                    if let me, await viewModel.leave(me: me) { onLeft() }
                }
            }
        } message: {
            Text("You'll stop getting its messages. Someone would have to add you back.")
        }
        .sheet(isPresented: $showAdd) {
            AddPeopleView(exclude: Set(viewModel.detail?.members.map(\.userId) ?? []), max: viewModel.room) { ids in
                Task { await viewModel.add(ids) }
            }
        }
        .task {
            await viewModel.load()
            name = viewModel.detail?.name ?? ""
        }
    }
}

struct AddPeopleView: View {
    let exclude: Set<Int>
    let max: Int
    var onAdd: ([Int]) -> Void
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @State private var people: [FollowUser]?
    @State private var failed = false
    @State private var selected: Set<Int> = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PeoplePicker(people: people, loadFailed: failed, exclude: exclude, max: max, selected: $selected)
                } header: {
                    Text("People you follow who follow you back")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.Theme.bgBase)
            .navigationTitle("Add people")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onAdd(selected.sorted())
                        dismiss()
                    }
                    .disabled(selected.isEmpty)
                }
            }
            .task {
                guard let id = authManager.currentUser?.id else { return }
                do { people = try await loadMutuals(userId: id) } catch { failed = true }
            }
        }
    }
}

// MARK: - Share music

/// Search an artist, then share the artist or one of their albums.
struct SharePickerView: View {
    /// Sends ("album" | "artist", id); true when it went, which closes the sheet.
    var onPick: (String, Int) async -> Bool
    /// Verified artists only (Story 67): the title of their track here, if any.
    var ownTrackTitle: String? = nil
    /// Set for verified artists: opens the upload form for their own track.
    var onOwnTrack: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = SharePickerViewModel()
    @State private var sending = false

    var body: some View {
        NavigationStack {
            List {
                if let artist = viewModel.artist {
                    Section {
                        Button {
                            pick("artist", artist.artistId)
                        } label: {
                            Label("Share \(artist.artistName)", systemImage: "person.wave.2.fill")
                                .foregroundStyle(Color.Theme.accentLight)
                        }
                    }
                    Section(viewModel.albums?.isEmpty == false ? "Or an album" : "") {
                        if let albums = viewModel.albums {
                            if albums.isEmpty {
                                Text("No albums yet.").foregroundStyle(Color.Theme.textSecondary)
                            }
                            ForEach(albums) { al in
                                Button { pick("album", al.albumId) } label: {
                                    HStack(spacing: 10) {
                                        CachedAsyncImage(url: al.albumImageUrl?.fullImageURL, cornerRadius: 6)
                                            .frame(width: 40, height: 40)
                                        VStack(alignment: .leading) {
                                            Text(al.albumName).foregroundStyle(Color.Theme.textPrimary).lineLimit(2)
                                            if let y = al.year {
                                                Text(y).font(.caption).foregroundStyle(Color.Theme.textSecondary)
                                            }
                                        }
                                    }
                                }
                            }
                        } else {
                            ProgressView()
                        }
                    }
                } else {
                    if let onOwnTrack, viewModel.query.isEmpty {
                        Section {
                            Button {
                                dismiss()
                                onOwnTrack()
                            } label: {
                                Label(ownTrackTitle.map { "Replace your track “\($0)”" } ?? "Share your own track",
                                      systemImage: "waveform.badge.plus")
                                    .foregroundStyle(Color.Theme.contrast)
                            }
                        }
                    }
                    if viewModel.searchFailed {
                        Text("Search didn't work. Try again.").foregroundStyle(Color.Theme.error)
                    } else if !viewModel.isSearching,
                              viewModel.query.trimmingCharacters(in: .whitespaces).count >= SharePickerViewModel.minQuery,
                              viewModel.results.isEmpty {
                        Text("No artists found.").foregroundStyle(Color.Theme.textSecondary)
                    }
                    ForEach(viewModel.results) { a in
                        Button { Task { await viewModel.open(a) } } label: {
                            HStack(spacing: 10) {
                                CachedAsyncImage(url: a.imageUrl?.fullImageURL, cornerRadius: 20)
                                    .frame(width: 40, height: 40)
                                Text(a.artistName).foregroundStyle(Color.Theme.textPrimary)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.Theme.bgBase)
            .disabled(sending)
            .searchable(text: $viewModel.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search artists")
            // Debounced: waits for a pause in typing, and a newer query cancels this one.
            .task(id: viewModel.query) {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await viewModel.search()
            }
            .navigationTitle(viewModel.artist?.artistName ?? "Share music")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if viewModel.artist != nil {
                        Button("Back") { viewModel.artist = nil }
                    } else {
                        Button("Cancel") { dismiss() }
                    }
                }
            }
        }
    }

    private func pick(_ type: String, _ id: Int) {
        sending = true
        Task {
            if await onPick(type, id) { dismiss() }
            sending = false
        }
    }
}
