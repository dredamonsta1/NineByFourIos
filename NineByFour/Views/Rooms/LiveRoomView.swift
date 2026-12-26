import SwiftUI
import LiveKit

/// A live room, full screen. Everyone can listen, watch, chat and raise a
/// hand; the host and anyone they bring on stage can talk and show their
/// camera. The host can bring people on stage, move them back, and end the
/// room. Every other person has a menu to report or block them (Guideline
/// 1.2: live content between users needs both).
struct LiveRoomView: View {
    let room: LiveRoom

    @Environment(\.dismiss) private var dismiss
    @Environment(AuthManager.self) private var authManager
    @Environment(AudioPlayer.self) private var audioPlayer
    @State private var session = LiveRoomSession()
    @State private var chatText = ""
    @State private var reportTarget: RoomPerson?
    @State private var blockTarget: RoomPerson?
    @State private var confirmEnd = false
    @State private var emoteLockedTip = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.Theme.bgBase.ignoresSafeArea()
                content
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if session.isHost {
                        Button("End") { confirmEnd = true }
                            .foregroundStyle(Color.Theme.error)
                    } else {
                        Button("Leave") { Task { await leave() } }
                            .foregroundStyle(Color.Theme.error)
                    }
                }
                ToolbarItem(placement: .principal) { LiveChip() }
            }
            .toolbarBackground(Color.Theme.bgBase, for: .navigationBar)
        }
        .task {
            // One sound source at a time: a sample or track stops on entry.
            await audioPlayer.stop()
            await session.join(room, myUsername: authManager.currentUser?.username ?? "me")
        }
        .sheet(item: $reportTarget) { person in
            if let userId = person.userId {
                ReportSheet(targetType: "user", targetId: userId, reportedUserId: userId, preview: person.name)
            }
        }
        .confirmationDialog(
            "Block \(blockTarget?.name ?? "")?",
            isPresented: Binding(get: { blockTarget != nil }, set: { if !$0 { blockTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button("Block", role: .destructive) {
                if let userId = blockTarget?.userId { Task { await session.block(userId: userId) } }
                blockTarget = nil
            }
        } message: {
            Text("You won't see or hear them in rooms, and they're blocked across StanBox.")
        }
        .confirmationDialog("End the room for everyone?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End room", role: .destructive) {
                Task {
                    await session.endForEveryone()
                    dismiss()
                }
            }
        } message: {
            Text("Everyone in the room will be disconnected.")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .idle, .connecting:
            VStack(spacing: 12) {
                ProgressView().tint(Color.Theme.accent)
                Text("Joining \(room.title)…").foregroundStyle(Color.Theme.textSecondary)
            }
        case .failed(let message), .ended(let message?):
            VStack(spacing: 16) {
                Text(message).foregroundStyle(Color.Theme.textPrimary).multilineTextAlignment(.center)
                Button("Back to rooms") { dismiss() }.foregroundStyle(Color.Theme.accentLight)
            }
            .padding(32)
        case .ended(nil):
            Color.clear.onAppear { dismiss() }
        case .connected:
            connected
        }
    }

    private var connected: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if session.justPromoted { promotedBanner }
                    if let error = session.mediaError { errorBanner(error) }
                    if session.isHost && !session.handsUp.isEmpty { handsBanner }
                    section("On stage (\(session.stage.count))") {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(session.stage) { person in
                                StageTile(person: person, handUp: session.handsUp.contains(person.id))
                                    .contextMenu { personMenu(person) }
                            }
                        }
                    }
                    if !session.listeners.isEmpty {
                        section("Listening (\(session.listeners.count))") {
                            FlowLayoutRow(people: session.listeners, handsUp: session.handsUp) { person in
                                personMenu(person)
                            }
                        }
                    }
                    section("Chat") { chatList }
                }
                .padding(16)
            }
            // Reactions float up over the stage and chat; taps go through.
            .overlay {
                ReactionOverlay(reactions: session.reactions)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            reactionBar
            controls
        }
    }

    /// One tap sends one reaction to everyone in the room (Story 62).
    private var reactionBar: some View {
        VStack(spacing: 2) {
            if !session.hostEmotes.isEmpty {
                emoteRow
            }
            emojiRow
        }
        .background(Color.Theme.bgCard)
    }

    /// The host's custom emotes (Story 62b). Fans with the host in their Top
    /// 20 can send them; everyone else sees them locked, with why.
    private var emoteRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(session.hostEmotes) { emote in
                    Button {
                        if session.canEmote {
                            Task { await session.reactEmote(emote.code) }
                        } else {
                            emoteLockedTip = true
                        }
                    } label: {
                        CachedAsyncImage(url: URL(string: emote.imageUrl), cornerRadius: 4)
                            .frame(width: 30, height: 30)
                            .opacity(session.canEmote ? 1 : 0.35)
                            .overlay(alignment: .bottomTrailing) {
                                if !session.canEmote {
                                    Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Color.Theme.textSecondary)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(session.canEmote ? "React :\(emote.code):" : ":\(emote.code): is locked")
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
        }
        .scrollIndicators(.hidden)
        .alert("Top 20 fans only", isPresented: $emoteLockedTip) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Add \(session.liveRoom?.hostUsername ?? room.hostUsername ?? "the host")'s artist page to your Top 20 to use these emotes.")
        }
    }

    private var emojiRow: some View {
        HStack(spacing: 4) {
            ForEach(RoomReactions.all, id: \.self) { emoji in
                Button {
                    Task { await session.react(emoji) }
                } label: {
                    Text(emoji)
                        .font(.title3)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("React \(emoji)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("React")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.liveRoom?.title ?? room.title)
                .font(.title3.bold())
                .foregroundStyle(Color.Theme.textPrimary)
            if let description = session.liveRoom?.description, !description.isEmpty {
                Text(description).font(.subheadline).foregroundStyle(Color.Theme.textSecondary)
            }
            if let host = session.liveRoom?.hostUsername ?? room.hostUsername {
                Text("Hosted by \(host)").font(.caption).foregroundStyle(Color.Theme.textSecondary)
            }
        }
    }

    private var promotedBanner: some View {
        banner("You're on stage. Tap the mic to talk, or the camera to be seen.", tint: Color.Theme.contrast)
    }

    private var handsBanner: some View {
        let count = session.handsUp.count
        return banner("\(count) \(count == 1 ? "hand" : "hands") raised. Long-press someone to bring them on stage.", tint: Color.Theme.accent)
    }

    private func errorBanner(_ text: String) -> some View {
        banner(text, tint: Color.Theme.error)
    }

    private func banner(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.Theme.textPrimary)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.2))
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var chatList: some View {
        VStack(alignment: .leading, spacing: 6) {
            if session.chat.isEmpty {
                Text("No messages yet. Say hi.")
                    .font(.footnote)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
            ForEach(session.chat) { line in
                let parts = line.mayEmote ? ChatEmotes.split(line.text, emotes: session.hostEmotes) : [.text(line.text)]
                if parts.contains(where: { if case .emote = $0 { return true } else { return false } }) {
                    // A line with the host's emotes in it.
                    HStack(alignment: .center, spacing: 3) {
                        Text(line.from).bold().foregroundStyle(line.isMe ? Color.Theme.contrast : Color.Theme.accentLight)
                        ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                            switch part {
                            case .text(let t):
                                Text(t).foregroundStyle(Color.Theme.textPrimary)
                            case .emote(let emote):
                                CachedAsyncImage(url: URL(string: emote.imageUrl), cornerRadius: 3)
                                    .frame(width: 22, height: 22)
                                    .accessibilityLabel(":\(emote.code):")
                            }
                        }
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    (Text(line.from).bold().foregroundColor(line.isMe ? Color.Theme.contrast : Color.Theme.accentLight)
                     + Text("  \(line.text)").foregroundColor(Color.Theme.textPrimary))
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if session.canSpeak {
                circleButton(session.micOn ? "mic.fill" : "mic.slash.fill",
                             active: session.micOn,
                             label: session.micOn ? "Mute your mic" : "Turn on your mic") {
                    Task { await session.toggleMic() }
                }
                circleButton(session.cameraOn ? "video.fill" : "video.slash.fill",
                             active: session.cameraOn,
                             label: session.cameraOn ? "Turn off your camera" : "Turn on your camera") {
                    Task { await session.toggleCamera() }
                }
            } else {
                circleButton(session.myHandUp ? "hand.raised.fill" : "hand.raised",
                             active: session.myHandUp,
                             label: session.myHandUp ? "Lower your hand" : "Raise your hand") {
                    Task { await session.toggleHand() }
                }
            }

            TextField("Message the room", text: $chatText)
                .textFieldStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.Theme.bgInput)
                .clipShape(Capsule())
                .foregroundStyle(Color.Theme.textPrimary)
                .submitLabel(.send)
                .onSubmit(sendChat)

            Button(action: sendChat) {
                Image(systemName: "paperplane.fill")
                    .foregroundStyle(Color.Theme.bgBase)
                    .frame(width: 44, height: 44)
                    .background(Color.Theme.contrast)
                    .clipShape(Circle())
            }
            .disabled(chatText.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Send")
        }
        .padding(12)
        .background(Color.Theme.bgCard)
    }

    private func circleButton(_ icon: String, active: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(active ? Color.Theme.bgBase : Color.Theme.textPrimary)
                .frame(width: 44, height: 44)
                .background(active ? Color.Theme.contrast : Color.Theme.bgInput)
                .clipShape(Circle())
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func personMenu(_ person: RoomPerson) -> some View {
        if session.isHost, !person.isMe, person.userId != nil {
            if person.isOnStage {
                if person.role != "host" {
                    Button { Task { await session.demote(person) } } label: {
                        Label("Move to audience", systemImage: "arrow.down.circle")
                    }
                }
            } else {
                Button { Task { await session.promote(person) } } label: {
                    Label(session.handsUp.contains(person.id) ? "Approve raised hand" : "Bring on stage",
                          systemImage: "arrow.up.circle")
                }
            }
        }
        if !person.isMe, person.userId != nil {
            Button { reportTarget = person } label: { Label("Report \(person.name)", systemImage: "flag") }
            Button(role: .destructive) { blockTarget = person } label: { Label("Block \(person.name)", systemImage: "hand.raised.slash") }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundStyle(Color.Theme.textSecondary)
            content()
        }
    }

    private func sendChat() {
        let text = chatText
        chatText = ""
        Task { await session.sendChat(text) }
    }

    private func leave() async {
        await session.leave()
        dismiss()
    }
}

private struct StageTile: View {
    let person: RoomPerson
    let handUp: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let video = person.video {
                SwiftUIVideoView(video, layoutMode: .fill)
            } else {
                Color.Theme.bgCard
                UserAvatar(imagePath: nil, name: person.name, size: 56)
            }
            HStack(spacing: 4) {
                Text(person.name).font(.caption.bold()).lineLimit(1)
                Text(person.role).font(.caption2)
                if handUp { Image(systemName: "hand.raised.fill").font(.caption2) }
            }
            .foregroundStyle(Color.Theme.textBright)
            .padding(6)
            .background(.black.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .padding(6)
        }
        .frame(height: 150)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(person.isSpeaking ? Color.Theme.contrast : Color.clear, lineWidth: 2)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(person.name), \(person.role)\(person.isSpeaking ? ", speaking" : "")")
    }
}

private struct FlowLayoutRow<Menu: View>: View {
    let people: [RoomPerson]
    let handsUp: Set<String>
    @ViewBuilder let menu: (RoomPerson) -> Menu

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 10)], spacing: 10) {
            ForEach(people) { person in
                VStack(spacing: 4) {
                    ZStack(alignment: .topTrailing) {
                        UserAvatar(imagePath: nil, name: person.name, size: 44)
                        if handsUp.contains(person.id) {
                            Image(systemName: "hand.raised.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.Theme.contrast)
                        }
                    }
                    Text(person.name)
                        .font(.caption2)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .lineLimit(1)
                }
                .contextMenu { menu(person) }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The reactions floating over the room. Each rises and fades over
/// `RoomReactions.floatSeconds`; with Reduce Motion they fade in place.
private struct ReactionOverlay: View {
    let reactions: [FloatingReaction]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(reactions) { reaction in
                    FloatingEmoji(reaction: reaction, height: geo.size.height)
                        .position(x: geo.size.width * reaction.x, y: geo.size.height - 24)
                }
            }
        }
        .clipped()
    }
}

private struct FloatingEmoji: View {
    let reaction: FloatingReaction
    let height: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var risen = false

    var body: some View {
        Group {
            if let emote = reaction.emote {
                CachedAsyncImage(url: URL(string: emote.imageUrl), cornerRadius: 4)
                    .frame(width: reaction.isMine ? 42 : 36, height: reaction.isMine ? 42 : 36)
            } else {
                Text(reaction.emoji ?? "")
                    .font(.system(size: reaction.isMine ? 38 : 32))
            }
        }
            .offset(y: risen && !reduceMotion ? -height * 0.7 : 0)
            .scaleEffect(risen || reduceMotion ? 1 : 0.6)
            .opacity(risen ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: RoomReactions.floatSeconds)) { risen = true }
            }
    }
}
