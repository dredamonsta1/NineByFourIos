import Foundation
import Observation

/// People you follow who follow you back: the only ones a group can add.
@MainActor
func loadMutuals(userId: Int) async throws -> [FollowUser] {
    async let following: [FollowUser] = APIClient.shared.request(endpoint: .following(userId: userId))
    async let followers: [FollowUser] = APIClient.shared.request(endpoint: .followers(userId: userId))
    let back = Set(try await followers.map(\.userId))
    return try await following
        .filter { back.contains($0.userId) }
        .sorted { $0.username.localizedCaseInsensitiveCompare($1.username) == .orderedAscending }
}

/// The server's reason for a refusal, or a fallback.
func groupErrorText(_ error: Error, _ fallback: String) -> String {
    switch error {
    case APIError.httpError(_, let message) where !message.isEmpty: return message
    case APIError.forbidden(let message?) where !message.isEmpty: return message
    default: return fallback
    }
}

/// A refusal with a message to show as is.
nonisolated struct GroupTrackError: LocalizedError, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// One group's chat: new messages every 5 seconds while it's open.
@Observable
final class GroupChatViewModel {
    static let pollSeconds: Double = 5

    let groupId: Int
    /// The group's current name (a push can open a chat before the list has
    /// loaded, and it may have been renamed).
    var name: String?
    var messages: [GroupMessage] = []
    var hasMore = false
    var isLoading = false
    var errorMessage: String?
    var sendError: String?
    var newMessageText = ""
    var isSending = false

    private var lastReadId = 0

    init(groupId: Int) {
        self.groupId = groupId
    }

    @MainActor
    func loadName() async {
        if let d: GroupDetail = try? await APIClient.shared.request(endpoint: .group(id: groupId)) { name = d.name }
    }

    /// The newest page, keeping older pages already loaded. Marks the group
    /// read when something new arrives (you're looking at it); returns true
    /// when it did, so the unread counts can refresh.
    @discardableResult
    @MainActor
    func loadLatest() async -> Bool {
        isLoading = messages.isEmpty
        defer { isLoading = false }
        do {
            let page: GroupMessagesPage = try await APIClient.shared.request(endpoint: .groupMessages(id: groupId))
            let firstNew = page.messages.first?.id ?? Int.max
            let fresh = Set(page.messages.map(\.id))
            messages = messages.filter { $0.id < firstNew && !fresh.contains($0.id) } + page.messages
            if messages.count == page.messages.count { hasMore = page.hasMore }
            errorMessage = nil
            return await markReadIfNew()
        } catch {
            if messages.isEmpty { errorMessage = groupErrorText(error, "Couldn't load messages.") }
            return false
        }
    }

    @MainActor
    func loadOlder() async {
        guard hasMore, let oldest = messages.first?.id else { return }
        guard let page: GroupMessagesPage = try? await APIClient.shared.request(
            endpoint: .groupMessages(id: groupId),
            queryItems: [URLQueryItem(name: "before", value: String(oldest))]
        ) else { return }
        let have = Set(messages.map(\.id))
        messages = page.messages.filter { !have.contains($0.id) } + messages
        hasMore = page.hasMore
    }

    @MainActor
    func send() async {
        let text = newMessageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSending else { return }
        isSending = true
        sendError = nil
        defer { isSending = false }
        do {
            let m: GroupMessage = try await APIClient.shared.request(
                endpoint: .sendGroupMessage(id: groupId), body: SendGroupMessageBody(content: text)
            )
            if !messages.contains(where: { $0.id == m.id }) { messages.append(m) }
            lastReadId = max(lastReadId, m.id)
            newMessageText = ""
        } catch {
            sendError = groupErrorText(error, "Couldn't send. Try again.")
        }
    }

    /// Sends an album or artist as a card on its own. True when it went.
    @MainActor
    func share(type: String, id: Int) async -> Bool {
        guard !isSending else { return false }
        isSending = true
        sendError = nil
        defer { isSending = false }
        do {
            let m: GroupMessage = try await APIClient.shared.request(
                endpoint: .sendGroupMessage(id: groupId),
                body: SendGroupMessageBody(content: "", shareType: type, shareId: id)
            )
            if !messages.contains(where: { $0.id == m.id }) { messages.append(m) }
            lastReadId = max(lastReadId, m.id)
            return true
        } catch {
            sendError = groupErrorText(error, "Couldn't share that. Try again.")
            return false
        }
    }

    // MARK: Tracks (Story 67)

    /// Your track in this group (one per artist): what a new upload replaces.
    func myTrack(userId: Int?) -> GroupMessage? {
        messages.last { $0.isTrack && $0.senderId == userId && $0.track != nil }
    }

    /// Uploads `data` privately to Cloudinary and shares it as `title`,
    /// replacing your earlier track here. Throws an error whose
    /// `localizedDescription` can be shown as is.
    @MainActor
    func shareTrack(data: Data, fileName: String, title: String) async throws {
        if let problem = GroupTrackLimits.problem(fileName: fileName, bytes: data.count) {
            throw GroupTrackError(problem)
        }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw GroupTrackError("Give the track a title.") }

        let signed: GroupTrackSignature
        do {
            signed = try await APIClient.shared.request(endpoint: .groupTrackSignature(id: groupId), body: EmptyBody())
        } catch {
            throw GroupTrackError(groupErrorText(error, "Couldn't start the upload."))
        }
        let uploaded = try await Self.uploadToCloudinary(signed, data: data, fileName: fileName)
        let result: ShareGroupTrackResponse
        do {
            result = try await APIClient.shared.request(
                endpoint: .shareGroupTrack(id: groupId),
                body: ShareGroupTrackBody(publicId: uploaded.publicId, title: title)
            )
        } catch {
            throw GroupTrackError(groupErrorText(error, "Couldn't share the track."))
        }
        messages = messages.filter { $0.id != result.replacedMessageId && $0.id != result.message.id } + [result.message]
        lastReadId = max(lastReadId, result.message.id)
    }

    /// Straight to Cloudinary, never through APIClient: that would send the
    /// StanBox login token to another site.
    nonisolated static func uploadToCloudinary(_ signed: GroupTrackSignature, data: Data, fileName: String) async throws -> CloudinaryUpload {
        guard let url = URL(string: signed.uploadUrl) else { throw GroupTrackError("Couldn't start the upload.") }
        var form = MultipartFormData()
        for (name, value) in [
            ("api_key", signed.apiKey), ("timestamp", String(signed.timestamp)), ("signature", signed.signature),
            ("folder", signed.folder), ("public_id", signed.publicId), ("allowed_formats", signed.allowedFormats),
            ("type", signed.type),
        ] { form.addField(named: name, value: value) }
        form.addFile(named: "file", fileName: fileName, mimeType: GroupTrackLimits.mimeType(fileName: fileName), data: data)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        let body = form.finalize()
        let (reply, response): (Data, URLResponse)
        do {
            (reply, response) = try await URLSession.shared.upload(for: request, from: body)
        } catch {
            throw GroupTrackError("The upload didn't go through. Check your connection and try again.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status), let uploaded = try? JSONDecoder().decode(CloudinaryUpload.self, from: reply) else {
            throw GroupTrackError("The upload didn't go through (\(status)). Try again.")
        }
        return uploaded
    }

    /// Takes your track in this group down.
    @MainActor
    func takeDownTrack() async throws {
        do {
            let r: RemoveGroupTrackResponse = try await APIClient.shared.request(endpoint: .removeGroupTrack(id: groupId))
            messages.removeAll { $0.id == r.removedMessageId }
        } catch {
            throw GroupTrackError(groupErrorText(error, "Couldn't take it down."))
        }
    }

    /// The player's id for a group track.
    static func playerId(messageId: Int) -> String { "group-track-\(messageId)" }

    /// A player track for a group track: a members-only signed link, fetched
    /// again if it's about to run out. No comment anchor: it's private to the group.
    @MainActor
    func nowPlaying(_ message: GroupMessage) async throws -> NowPlayingTrack {
        guard let track = message.track else { throw GroupTrackError("This track was taken down.") }
        let groupId = groupId
        let fetch: @Sendable () async throws -> GroupTrackStream = {
            try await APIClient.shared.request(endpoint: .groupTrackStream(groupId: groupId, messageId: message.id))
        }
        let link: GroupTrackStream
        do { link = try await fetch() } catch { throw GroupTrackError(groupErrorText(error, "Couldn't play this track.")) }
        guard let url = URL(string: link.url) else { throw GroupTrackError("Couldn't play this track.") }
        return NowPlayingTrack(
            id: Self.playerId(messageId: message.id),
            title: track.title,
            subtitle: track.artistName,
            artworkUrl: track.artistImage,
            audioUrl: url,
            audioUrlExpiresAt: link.expiresAt.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            refreshAudioUrl: {
                let fresh = try await fetch()
                guard let u = URL(string: fresh.url) else { throw APIError.invalidResponse }
                return u
            }
        )
    }

    @MainActor
    private func markReadIfNew() async -> Bool {
        guard let last = messages.last?.id, last > lastReadId else { return false }
        lastReadId = last
        let r: GroupReadResponse? = try? await APIClient.shared.request(endpoint: .markGroupRead(id: groupId), body: EmptyBody())
        return r != nil
    }
}

/// A group's members and settings: mute and leave for everyone; rename, add
/// and remove for the owner.
@Observable
final class GroupDetailsViewModel {
    let groupId: Int
    var detail: GroupDetail?
    var errorMessage: String?
    var isBusy = false

    init(groupId: Int) {
        self.groupId = groupId
    }

    func isOwner(_ userId: Int?) -> Bool { detail?.ownerId == userId }
    var room: Int { GroupLimits.maxMembers - (detail?.members.count ?? 0) }

    @MainActor
    func load() async {
        do {
            detail = try await APIClient.shared.request(endpoint: .group(id: groupId))
            errorMessage = nil
        } catch {
            errorMessage = groupErrorText(error, "Couldn't load the group.")
        }
    }

    @MainActor
    private func act<T>(_ fallback: String, _ work: () async throws -> T) async -> T? {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do { return try await work() } catch {
            errorMessage = groupErrorText(error, fallback)
            return nil
        }
    }

    @MainActor
    func rename(_ name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let d: GroupDetail = await act("Couldn't rename the group.", {
            try await APIClient.shared.request(endpoint: .renameGroup(id: groupId), body: RenameGroupBody(name: trimmed))
        }) { detail = d }
    }

    @MainActor
    func add(_ userIds: [Int]) async {
        guard !userIds.isEmpty else { return }
        if let d: GroupDetail = await act("Couldn't add them.", {
            try await APIClient.shared.request(endpoint: .addGroupMembers(id: groupId), body: AddGroupMembersBody(userIds: userIds))
        }) { detail = d }
    }

    @MainActor
    func remove(_ userId: Int) async {
        let r: GroupLeaveResponse? = await act("Couldn't remove them.", {
            try await APIClient.shared.request(endpoint: .removeGroupMember(groupId: groupId, userId: userId))
        })
        if r != nil { await load() }
    }

    /// True once you're out of the group.
    @MainActor
    func leave(me: Int) async -> Bool {
        let r: GroupLeaveResponse? = await act("Couldn't leave the group.", {
            try await APIClient.shared.request(endpoint: .removeGroupMember(groupId: groupId, userId: me))
        })
        return r != nil
    }

    @MainActor
    func toggleMute() async {
        guard let d = detail else { return }
        if let r: GroupMuteResponse = await act("Couldn't change that.", {
            try await APIClient.shared.request(endpoint: .muteGroup(id: groupId), body: GroupMuteResponse(muted: !d.muted))
        }) { detail?.muted = r.muted }
    }
}

/// Starting a group: a name and at least one mutual follow.
@Observable
final class NewGroupViewModel {
    var name = ""
    var selected: Set<Int> = []
    var people: [FollowUser]?
    var loadFailed = false
    var errorMessage: String?
    var isSaving = false

    var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !selected.isEmpty && !isSaving
    }

    @MainActor
    func loadPeople(userId: Int) async {
        do { people = try await loadMutuals(userId: userId) } catch { loadFailed = true }
    }

    func toggle(_ id: Int, max: Int = GroupLimits.maxMembers - 1) {
        if selected.contains(id) { selected.remove(id) } else if selected.count < max { selected.insert(id) }
    }

    @MainActor
    func create() async -> GroupDetail? {
        guard canCreate else { return nil }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            return try await APIClient.shared.request(
                endpoint: .createGroup,
                body: CreateGroupBody(name: name.trimmingCharacters(in: .whitespacesAndNewlines), userIds: selected.sorted())
            )
        } catch {
            errorMessage = groupErrorText(error, "Couldn't start the group. Try again.")
            return nil
        }
    }
}

/// Finding music to share: search an artist, then their albums.
@Observable
final class SharePickerViewModel {
    static let minQuery = 2

    var query = ""
    var results: [Artist] = []
    var isSearching = false
    var searchFailed = false
    var artist: Artist?
    var albums: [Album]?

    /// Runs the search for the current query (the view debounces it).
    @MainActor
    func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= Self.minQuery else {
            results = []
            return
        }
        isSearching = true
        defer { isSearching = false }
        do {
            let r: PaginatedArtistResponse = try await APIClient.shared.request(
                endpoint: .artists,
                queryItems: [URLQueryItem(name: "search", value: term), URLQueryItem(name: "limit", value: "8")]
            )
            // A slower answer for an older query doesn't replace a newer one.
            guard term == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            results = r.artists
            searchFailed = false
        } catch {
            searchFailed = true
        }
    }

    @MainActor
    func open(_ a: Artist) async {
        artist = a
        albums = nil
        let r: SingleArtistResponse? = try? await APIClient.shared.request(endpoint: .artist(id: a.artistId))
        albums = r?.artist.albums ?? []
    }
}
