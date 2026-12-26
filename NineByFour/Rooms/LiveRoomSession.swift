import Foundation
import LiveKit
import Observation

/// One person in a room, as the screen shows them.
struct RoomPerson: Identifiable {
    let id: String            // LiveKit identity = StanBox user id, as a string
    let userId: Int?
    let name: String
    let role: String
    let isSpeaking: Bool
    let video: VideoTrack?
    let isMe: Bool

    var isOnStage: Bool { role == "host" || role == "speaker" }
}

struct RoomChatLine: Identifiable, Equatable {
    let id = UUID()
    let from: String
    let text: String
    let isMe: Bool
    /// The sender may use the host's emotes, so ":code:" shows as the emote.
    var mayEmote: Bool = false
}

/// A joined live room. Wraps a LiveKit `Room` and turns its callbacks into
/// plain state for SwiftUI.
///
/// Phase 1: listen, watch, chat, raise a hand. Phase 2: speak (mic and
/// camera) when you're the host or the host has promoted you, and the host's
/// controls: promote, move back to the audience, end the room.
///
/// Interoperates with the web room: same LiveKit room, same data-message
/// JSON (RoomMessage). Listeners can't publish audio or video (the backend's
/// token says so); they can send chat and raised hands.
///
/// Blocked users (GET /moderation/blocks, plus anyone blocked from inside the
/// room) are left out of the stage, the listener list and the chat.
@MainActor
@Observable
final class LiveRoomSession {
    enum Phase: Equatable {
        case idle, connecting, connected, ended(String?), failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var liveRoom: LiveRoom?
    private(set) var stage: [RoomPerson] = []
    private(set) var listeners: [RoomPerson] = []
    private(set) var chat: [RoomChatLine] = []
    private(set) var handsUp: Set<String> = []
    /// Reactions floating over the stage right now (Story 62).
    private(set) var reactions: [FloatingReaction] = []
    /// The host's custom emotes (Story 62b), and whether we may send them:
    /// the server says so in our signed room metadata.
    private(set) var hostEmotes: [ArtistEmote] = []
    private(set) var canEmote = false
    private(set) var myHandUp = false
    /// Our role from the token metadata: "host", "speaker" or "listener".
    private(set) var myRole = "listener"
    /// Publishing rights, from LiveKit: the host always, a speaker once
    /// promoted. Gone again if the host moves us back to the audience.
    private(set) var canSpeak = false
    private(set) var micOn = false
    private(set) var cameraOn = false
    /// Shown after a promotion, until you first turn the mic on.
    private(set) var justPromoted = false
    /// The last mic or camera problem (most often: permission denied).
    private(set) var mediaError: String?

    var isHost: Bool { myRole == "host" }
    private(set) var blockedUserIds: Set<Int> = []

    private let room = Room()
    private var myUsername = ""
    private var delegateBridge: RoomDelegateBridge?
    private var myReactionLimit = RoomRateLimiter()
    private var othersReactionLimit = RoomRateLimiter()

    func join(_ target: LiveRoom, myUsername: String) async {
        guard phase == .idle || phase.isOver else { return }
        phase = .connecting
        liveRoom = target
        self.myUsername = myUsername
        chat = []
        reactions = []
        hostEmotes = []
        canEmote = false
        handsUp = []
        myHandUp = false
        myRole = "listener"
        canSpeak = false
        micOn = false
        cameraOn = false
        justPromoted = false
        mediaError = nil

        await loadBlockedUsers()

        do {
            let join: RoomJoinResponse = try await APIClient.shared.request(
                endpoint: .roomToken(roomId: target.roomId)
            )
            liveRoom = join.room
            let bridge = RoomDelegateBridge(session: self)
            delegateBridge = bridge
            room.add(delegate: bridge)
            try await room.connect(url: join.livekitUrl, token: join.token)
            phase = .connected
            refresh()
            await loadHostEmotes(artistId: join.room.hostArtistId)
        } catch let APIError.httpError(statusCode, _) where statusCode == 410 {
            phase = .ended("This room has ended.")
        } catch {
            phase = .failed("Couldn't join the room. Check your connection and try again.")
        }
    }

    // MARK: - Speaking (Phase 2)

    func toggleMic() async {
        guard canSpeak else { return }
        let next = !micOn
        do {
            try await room.localParticipant.setMicrophone(enabled: next)
            micOn = next
            if next { justPromoted = false }
            mediaError = nil
        } catch {
            mediaError = "Couldn't turn on the microphone. Allow StanBox to use it in Settings → Privacy → Microphone."
        }
    }

    func toggleCamera() async {
        guard canSpeak else { return }
        let next = !cameraOn
        do {
            try await room.localParticipant.setCamera(enabled: next)
            cameraOn = next
            mediaError = nil
            refresh()
        } catch {
            mediaError = "Couldn't turn on the camera. Allow StanBox to use it in Settings → Privacy → Camera."
        }
    }

    // MARK: - Host controls (Phase 2)

    /// Bring a listener on stage (approving a raised hand, or inviting them).
    func promote(_ person: RoomPerson) async {
        guard isHost, let roomId = liveRoom?.roomId, let userId = person.userId else { return }
        do {
            try await APIClient.shared.requestVoid(endpoint: .promoteInRoom(roomId: roomId, userId: userId))
            handsUp.remove(person.id)
            await send(.handApproved(identity: person.id))
        } catch {
            mediaError = "Couldn't bring \(person.name) on stage. Try again."
        }
    }

    /// Move a speaker back to the audience. LiveKit drops their mic and camera.
    func demote(_ person: RoomPerson) async {
        guard isHost, let roomId = liveRoom?.roomId, let userId = person.userId else { return }
        do {
            try await APIClient.shared.requestVoid(endpoint: .demoteInRoom(roomId: roomId, userId: userId))
        } catch {
            mediaError = "Couldn't move \(person.name) to the audience. Try again."
        }
    }

    /// Ends the room for everyone: marked ended on StanBox, closed on LiveKit.
    func endForEveryone() async {
        guard isHost, let roomId = liveRoom?.roomId else { return }
        try? await APIClient.shared.requestVoid(endpoint: .endRoom(roomId: roomId))
        await leave()
    }

    func leave() async {
        if myHandUp { await send(.lowerHand) }
        if micOn || cameraOn {
            _ = try? await room.localParticipant.setMicrophone(enabled: false)
            _ = try? await room.localParticipant.setCamera(enabled: false)
            micOn = false
            cameraOn = false
        }
        await room.disconnect()
        if let bridge = delegateBridge { room.remove(delegate: bridge) }
        delegateBridge = nil
        phase = .ended(nil)
    }

    func sendChat(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, phase == .connected else { return }
        let capped = String(trimmed.prefix(RoomMessage.maxChatLength))
        chat.append(RoomChatLine(from: myUsername, text: capped, isMe: true, mayEmote: canEmote))
        await send(.chat(username: myUsername, text: capped))
    }

    /// Tap a reaction: it floats on your screen at once and goes to the room.
    /// Returns false when it's not a room reaction or you're over the limit.
    @discardableResult
    func react(_ emoji: String) async -> Bool {
        guard phase == .connected, RoomReactions.all.contains(emoji), myReactionLimit.allow("me") else { return false }
        float(emoji, isMine: true)
        await send(.reaction(emoji: emoji), reliable: false)
        return true
    }

    /// Send one of the host's emotes as a reaction (Story 62b).
    @discardableResult
    func reactEmote(_ code: String) async -> Bool {
        guard phase == .connected, canEmote, let emote = hostEmotes.first(where: { $0.code == code }),
              myReactionLimit.allow("me") else { return false }
        float(emote: emote, isMine: true)
        await send(.emoteReaction(code: code), reliable: false)
        return true
    }

    func emote(for code: String) -> ArtistEmote? { hostEmotes.first { $0.code == code } }

    func setHostEmotes(_ emotes: [ArtistEmote]) { hostEmotes = emotes }

    private func loadHostEmotes(artistId: Int?) async {
        guard let artistId else { return }
        if let res: ArtistEmotesResponse = try? await APIClient.shared.request(endpoint: .artistEmotes(artistId: artistId)) {
            hostEmotes = res.emotes
        }
    }

    func toggleHand() async {
        guard phase == .connected else { return }
        myHandUp.toggle()
        await send(myHandUp ? .raiseHand : .lowerHand)
    }

    /// Block from inside the room: hidden here at once, and blocked across
    /// StanBox (feed, messages, profile) through the usual endpoint.
    func block(userId: Int) async {
        blockedUserIds.insert(userId)
        refresh()
        try? await APIClient.shared.requestVoid(endpoint: .blockUser(userId: userId))
    }

    // MARK: - Callbacks (from RoomDelegateBridge, on the main actor)

    func refresh() {
        var people: [RoomPerson] = []
        let local = room.localParticipant
        let localMeta = RoomParticipantMeta.parse(local.metadata)
        applyMyRole(localMeta.role, canPublish: local.permissions.canPublish)
        canEmote = localMeta.emotes
        people.append(person(local, meta: localMeta, isMe: true))

        for participant in room.remoteParticipants.values {
            let meta = RoomParticipantMeta.parse(participant.metadata)
            let userId = meta.userId ?? participant.identity.flatMap { Int($0.stringValue) }
            if let userId, blockedUserIds.contains(userId) { continue }
            people.append(person(participant, meta: meta, isMe: false))
        }

        // Host first, then speakers, then by name, so tiles don't reshuffle.
        let order: (RoomPerson, RoomPerson) -> Bool = {
            if ($0.role == "host") != ($1.role == "host") { return $0.role == "host" }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        stage = people.filter(\.isOnStage).sorted(by: order)
        listeners = people.filter { !$0.isOnStage }.sorted(by: order)
        handsUp = handsUp.filter { id in people.contains { $0.id == id } }
    }

    /// `senderMayEmote`: the sender's server-signed metadata allows the
    /// host's emotes. Emotes from anyone else aren't shown.
    func received(_ data: Data, fromIdentity identity: String?, senderMayEmote: Bool = false) {
        guard let message = RoomMessage.decode(data) else { return }
        if let identity, let userId = Int(identity), blockedUserIds.contains(userId) { return }
        switch message {
        case .chat(let username, let text):
            chat.append(RoomChatLine(from: username, text: text, isMe: false, mayEmote: senderMayEmote))
            if chat.count > 200 { chat.removeFirst(chat.count - 200) }
        case .raiseHand:
            if let identity { handsUp.insert(identity) }
        case .lowerHand:
            if let identity { handsUp.remove(identity) }
        case .handApproved(let target):
            if target == room.localParticipant.identity?.stringValue {
                myHandUp = false
            }
            handsUp.remove(target)
        case .handDenied(let target):
            if target == room.localParticipant.identity?.stringValue { myHandUp = false }
            handsUp.remove(target)
        case .reaction(let emoji):
            guard let identity, othersReactionLimit.allow(identity) else { return }
            float(emoji, isMine: false)
        case .emoteReaction(let code):
            guard senderMayEmote, let identity, let emote = emote(for: code),
                  othersReactionLimit.allow(identity) else { return }
            float(emote: emote, isMine: false)
        }
    }

    func disconnected(_ reason: String?) {
        if phase == .connected { phase = .ended(reason ?? "The room has ended.") }
    }

    /// Applies a role or permission change for us: promoted (show the mic),
    /// or moved back to the audience (LiveKit has already dropped our tracks,
    /// so the controls follow).
    func applyMyRole(_ role: String, canPublish: Bool) {
        let couldSpeak = canSpeak
        myRole = role
        canSpeak = canPublish || role == "host"
        if canSpeak && !couldSpeak && role != "host" {
            justPromoted = true
            myHandUp = false
        }
        if !canSpeak {
            micOn = false
            cameraOn = false
            justPromoted = false
        }
    }

    // MARK: - Private

    private func person(_ participant: Participant, meta: RoomParticipantMeta, isMe: Bool) -> RoomPerson {
        let identity = participant.identity?.stringValue ?? UUID().uuidString
        let name = participant.name?.nilIfEmpty ?? meta.username ?? "Guest"
        return RoomPerson(
            id: identity,
            userId: meta.userId ?? Int(identity),
            name: isMe ? "\(name) (you)" : name,
            role: meta.role,
            isSpeaking: participant.isSpeaking,
            video: participant.firstCameraVideoTrack,
            isMe: isMe
        )
    }

    /// Reactions go out unreliable: a dropped one doesn't matter, and they
    /// shouldn't queue up behind (or hold up) chat.
    private func send(_ message: RoomMessage, reliable: Bool = true) async {
        try? await room.localParticipant.publish(
            data: message.encoded(),
            options: DataPublishOptions(reliable: reliable)
        )
    }

    /// Shows a reaction, then removes it once it has floated away.
    func float(_ emoji: String, isMine: Bool) {
        add(FloatingReaction(emoji: emoji, x: Double.random(in: 0.1...0.9), isMine: isMine))
    }

    func float(emote: ArtistEmote, isMine: Bool) {
        add(FloatingReaction(emoji: nil, emote: emote, x: Double.random(in: 0.1...0.9), isMine: isMine))
    }

    private func add(_ reaction: FloatingReaction) {
        reactions.append(reaction)
        if reactions.count > RoomReactions.maxOnScreen {
            reactions.removeFirst(reactions.count - RoomReactions.maxOnScreen)
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(RoomReactions.floatSeconds))
            self?.reactions.removeAll { $0.id == reaction.id }
        }
    }

    private func loadBlockedUsers() async {
        if let response: BlockedUsersResponse = try? await APIClient.shared.request(endpoint: .blockedUsers) {
            blockedUserIds = Set(response.blocks.map(\.userId))
        }
    }
}

private extension LiveRoomSession.Phase {
    var isOver: Bool {
        switch self {
        case .ended, .failed: return true
        default: return false
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// LiveKit calls its delegates off the main thread. This forwards the events
/// the screen cares about to the session on the main actor.
final class RoomDelegateBridge: NSObject, RoomDelegate, @unchecked Sendable {
    private weak var session: LiveRoomSession?

    init(session: LiveRoomSession) { self.session = session }

    private func refresh() {
        Task { @MainActor [weak session] in session?.refresh() }
    }

    nonisolated func room(_ room: Room, participantDidConnect participant: RemoteParticipant) { refresh() }
    nonisolated func room(_ room: Room, participantDidDisconnect participant: RemoteParticipant) { refresh() }
    nonisolated func room(_ room: Room, participant: Participant, didUpdateMetadata metadata: String?) { refresh() }
    nonisolated func room(_ room: Room, participant: Participant, didUpdateName name: String) { refresh() }
    nonisolated func room(_ room: Room, didUpdateSpeakingParticipants participants: [Participant]) { refresh() }
    nonisolated func room(_ room: Room, participant: RemoteParticipant, didSubscribeTrack publication: RemoteTrackPublication) { refresh() }
    nonisolated func room(_ room: Room, participant: RemoteParticipant, didUnsubscribeTrack publication: RemoteTrackPublication) { refresh() }
    nonisolated func room(_ room: Room, participant: Participant, trackPublication: TrackPublication, didUpdateIsMuted isMuted: Bool) { refresh() }
    nonisolated func room(_ room: Room, participant: Participant, didUpdatePermissions permissions: ParticipantPermissions) { refresh() }
    nonisolated func room(_ room: Room, participant: LocalParticipant, didPublishTrack publication: LocalTrackPublication) { refresh() }
    nonisolated func room(_ room: Room, participant: LocalParticipant, didUnpublishTrack publication: LocalTrackPublication) { refresh() }
    nonisolated func room(_ room: Room, participant: RemoteParticipant, didPublishTrack publication: RemoteTrackPublication) { refresh() }
    nonisolated func room(_ room: Room, participant: RemoteParticipant, didUnpublishTrack publication: RemoteTrackPublication) { refresh() }

    nonisolated func room(_ room: Room, participant: RemoteParticipant?, didReceiveData data: Data, forTopic topic: String, encryptionType: EncryptionType) {
        let identity = participant?.identity?.stringValue
        let mayEmote = RoomParticipantMeta.parse(participant?.metadata).emotes
        Task { @MainActor [weak session] in session?.received(data, fromIdentity: identity, senderMayEmote: mayEmote) }
    }

    nonisolated func room(_ room: Room, didDisconnectWithError error: LiveKitError?) {
        Task { @MainActor [weak session] in session?.disconnected(nil) }
    }
}
