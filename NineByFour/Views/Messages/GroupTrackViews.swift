import SwiftUI
import UniformTypeIdentifiers

// Story 67: verified artists share a track of their own in a group chat.
// Everyone in the group can play the whole track; nobody outside it can.

/// A shared track inside a message bubble: play/pause, title, artist and
/// length, and Take down on your own.
struct GroupTrackCard: View {
    let message: GroupMessage
    let track: GroupTrack
    let isSent: Bool
    var onPlay: () async throws -> NowPlayingTrack
    var onTakeDown: (() async throws -> Void)?

    @Environment(AudioPlayer.self) private var audioPlayer
    @State private var loading = false
    @State private var removing = false
    @State private var error: String?

    private var isThis: Bool { audioPlayer.currentTrack?.id == GroupChatViewModel.playerId(messageId: message.id) }
    private var playing: Bool { isThis && audioPlayer.isPlaying }
    private var textColor: Color { isSent ? Color.Theme.onColor : Color.Theme.textPrimary }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button { play() } label: {
                    ZStack {
                        Circle().fill(Color.Theme.contrast)
                        if loading {
                            ProgressView().tint(Color.Theme.bgBase)
                        } else {
                            Image(systemName: playing ? "pause.fill" : "play.fill")
                                .font(.system(size: 16, weight: .bold))
                                // Text on the contrast colour is bgBase, never white.
                                .foregroundStyle(Color.Theme.bgBase)
                        }
                    }
                    .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(loading)
                .accessibilityLabel(playing ? "Pause \(track.title)" : "Play \(track.title)")

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(textColor)
                        .lineLimit(2)
                    Text([track.artistName, track.durationText].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(textColor.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            if let onTakeDown {
                Button(removing ? "Removing…" : "Take down") {
                    removing = true
                    error = nil
                    Task {
                        do { try await onTakeDown() } catch {
                            self.error = error.localizedDescription
                            removing = false
                        }
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(textColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .overlay(Capsule().stroke(textColor.opacity(0.7), lineWidth: 1))
                .padding(.leading, 56)
                .disabled(removing)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(Color.Theme.error)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(isSent ? 0.2 : 0.08)))
        .frame(maxWidth: 260, alignment: .leading)
    }

    private func play() {
        if isThis {
            audioPlayer.togglePlayPause()
            return
        }
        loading = true
        error = nil
        Task {
            do {
                let t = try await onPlay()
                await audioPlayer.play(track: t)
            } catch {
                self.error = error.localizedDescription
            }
            loading = false
        }
    }
}

/// The form for sharing your own track: pick a file from Files, name it, share.
struct TrackUploadView: View {
    /// The title of the track this replaces, if any.
    let current: String?
    var onShare: (Data, String, String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var fileName: String?
    @State private var data: Data?
    @State private var title = ""
    @State private var error: String?
    @State private var sharing = false

    static let types: [UTType] = [.mp3, .mpeg4Audio, .wav, UTType(filenameExtension: "aac") ?? .audio]

    private var canShare: Bool {
        data != nil && !title.trimmingCharacters(in: .whitespaces).isEmpty && !sharing && error == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Your own music only. Everyone in this group can play the whole track; nobody outside it can."
                         + (current.map { " This replaces “\($0)”." } ?? " One track per group; you can swap it or take it down any time."))
                        .font(.footnote)
                        .foregroundStyle(Color.Theme.textSecondary)
                }
                Section("Audio file") {
                    Button {
                        picking = true
                    } label: {
                        Label(fileName ?? "Choose from Files", systemImage: "doc.badge.plus")
                    }
                    .disabled(sharing)
                    Text("MP3, M4A, WAV or AAC, up to 50 MB and 15 minutes")
                        .font(.caption)
                        .foregroundStyle(Color.Theme.textSecondary)
                }
                Section("Title") {
                    TextField("Title", text: $title)
                        .disabled(sharing)
                        .onChange(of: title) { _, t in
                            if t.count > GroupTrackLimits.titleMax { title = String(t.prefix(GroupTrackLimits.titleMax)) }
                        }
                }
                if let error {
                    Section { Text(error).foregroundStyle(Color.Theme.error) }
                }
                Section {
                    Button {
                        share()
                    } label: {
                        HStack {
                            Text(sharing ? "Uploading…" : current == nil ? "Share track" : "Replace track")
                                .fontWeight(.bold)
                            if sharing { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(!canShare)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.Theme.bgBase)
            .navigationTitle("Share your track")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(sharing)
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: Self.types) { result in
                choose(result)
            }
            .interactiveDismissDisabled(sharing)
        }
    }

    private func choose(_ result: Result<URL, Error>) {
        error = nil
        guard case .success(let url) = result else {
            error = "Couldn't open that file."
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let bytes = try? Data(contentsOf: url) else {
            error = "Couldn't read that file."
            return
        }
        fileName = url.lastPathComponent
        data = bytes
        error = GroupTrackLimits.problem(fileName: url.lastPathComponent, bytes: bytes.count)
        if title.isEmpty { title = GroupTrackLimits.title(fromFileName: url.lastPathComponent) }
    }

    private func share() {
        guard let data, let fileName else { return }
        sharing = true
        error = nil
        Task {
            do {
                try await onShare(data, fileName, title)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            sharing = false
        }
    }
}
