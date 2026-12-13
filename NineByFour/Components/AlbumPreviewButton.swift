import SwiftUI

// StanBox-uploaded audio: the public 30s preview clip (GET /albums/:id/preview).
// Used by the artist sheet and by album drop posts in the feed (Story 49).
// Public 30s preview clip. Wires directly into the shared AudioPlayer,
// so PlayerBar + lockscreen light up the same way as a paid stream —
// only difference is the source URL and the "preview-<id>" track ID.
struct AlbumPreviewButton: View {
    let album: Album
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
                        .tint(Color.Theme.accent)
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: iconName).font(.caption2)
                }
                Text(labelText).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(Color.Theme.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.Theme.accent.opacity(0.12))
            .cornerRadius(10)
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
            return audioPlayer.isPlaying ? "pause.circle.fill" : "play.circle.fill"
        }
        return "play.circle.fill"
    }

    private var labelText: String {
        if isActive {
            return audioPlayer.isPlaying ? "Playing" : "Paused"
        }
        return "Preview"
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
            let track = NowPlayingTrack(
                id: trackId,
                title: (response.albumName ?? album.albumName) + " · Preview",
                subtitle: nil,
                artworkUrl: response.albumImageUrl ?? album.albumImageUrl,
                audioUrl: url,
                // The clip is cut from one track; pin comments to it when the
                // server says which, as the web does.
                commentAnchor: SongCommentAnchor(trackId: response.sourceTrackId, albumId: album.albumId)
            )
            await audioPlayer.play(track: track)
        } catch let error as APIError {
            previewError = error.errorDescription
            showPreviewError = true
        } catch {
            previewError = "Couldn't fetch the preview. Check your connection."
            showPreviewError = true
        }
    }
}
