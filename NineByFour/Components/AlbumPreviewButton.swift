import SwiftUI

// StanBox-uploaded audio: the public 30s preview clip (GET /albums/:id/preview).
// Used by the artist sheet and by album drop posts in the feed (Story 49).
// Public 30s preview clip. Wires directly into the shared AudioPlayer,
// so PlayerBar + lockscreen light up the same way as a paid stream —
// only difference is the source URL and the "preview-<id>" track ID.
struct AlbumPreviewButton: View {
    let album: Album
    /// The big chartreuse "Play sample" button on Home's billboard, instead
    /// of the small accent pill.
    var prominent = false
    @Environment(AudioPlayer.self) private var audioPlayer
    @State private var isFetching = false
    @State private var previewError: String?
    @State private var showPreviewError = false

    private var trackId: String { "preview-\(album.albumId)" }
    private var isActive: Bool { audioPlayer.currentTrack?.id == trackId }
    private var isBusy: Bool { isFetching || (isActive && audioPlayer.isLoading) }

    var body: some View {
        Button(action: handleTap) {
            HStack(spacing: 4) {
                if isBusy {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(prominent ? Color.Theme.bgBase : Color.Theme.accent)
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: iconName).font(prominent ? .caption : .caption2)
                }
                Text(labelText).font(prominent ? .caption.weight(.bold) : .caption2.weight(.semibold))
            }
            .modifier(PreviewButtonLook(prominent: prominent))
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .alert("Preview unavailable", isPresented: $showPreviewError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(previewError ?? "Try again in a moment.")
        }
    }

    private var iconName: String {
        if isActive {
            if prominent { return audioPlayer.isPlaying ? "pause.fill" : "play.fill" }
            return audioPlayer.isPlaying ? "pause.circle.fill" : "play.circle.fill"
        }
        return prominent ? "play.fill" : "play.circle.fill"
    }

    private var labelText: String {
        if isActive {
            return audioPlayer.isPlaying ? "Playing" : "Paused"
        }
        return prominent ? "Play sample" : "Preview"
    }

    private func handleTap() {
        if isActive {
            audioPlayer.togglePlayPause()
            return
        }
        Task { await startPreview() }
    }

    @MainActor
    private func startPreview() async {
        guard !isFetching else { return }
        isFetching = true
        defer { isFetching = false }

        do {
            let response: AlbumPreviewResponse = try await APIClient.shared.request(
                endpoint: .albumPreview(id: album.albumId)
            )
            guard let url = URL(string: response.url) else {
                previewError = "The preview link came back malformed."
                showPreviewError = true
                return
            }
            await audioPlayer.play(track: .albumPreview(response, album: album, url: url))
        } catch let error as APIError {
            previewError = error.errorDescription
            showPreviewError = true
        } catch {
            previewError = "Couldn't fetch the preview. Check your connection."
            showPreviewError = true
        }
    }
}

private struct PreviewButtonLook: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content
                .foregroundStyle(Color.Theme.bgBase)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.Theme.contrast))
        } else {
            content
                .foregroundStyle(Color.Theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.Theme.accent.opacity(0.12))
                .cornerRadius(10)
        }
    }
}
