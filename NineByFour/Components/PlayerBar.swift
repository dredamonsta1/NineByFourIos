import SwiftUI

struct PlayerBar: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(AuthManager.self) private var authManager

    @State private var comments = SongCommentsViewModel()

    var body: some View {
        @Bindable var comments = comments
        if let track = player.currentTrack {
            VStack(spacing: 6) {
                if let pinned = comments.pinnedMarker {
                    PinnedCommentView(
                        comment: pinned,
                        onJump: {
                            player.seek(to: Double(pinned.timestampSeconds))
                            comments.unpin()
                        },
                        onClose: { comments.unpin() }
                    )
                }
                controls(for: track)
                SeekBar(
                    currentTime: player.currentTime,
                    duration: player.duration,
                    markers: comments.markers,
                    pinnedMarkerId: comments.pinnedMarkerId,
                    onSeek: { player.seek(to: $0) },
                    onTapMarker: { comments.toggleMarker($0) }
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.Theme.bgCardElevated)
            .overlay(
                Rectangle()
                    .frame(height: 1)
                    .foregroundStyle(Color.Theme.borderDefault),
                alignment: .top
            )
            .task(id: track.id) {
                await comments.trackChanged(to: track)
            }
            .sheet(item: $comments.composer) { composer in
                SongCommentSheet(composer: composer, comments: comments)
            }
        }
    }

    @ViewBuilder
    private func controls(for track: NowPlayingTrack) -> some View {
            HStack(spacing: 12) {
                FrequencyVisualizer(bars: player.fftBars, tint: Color.Theme.accent)
                    .frame(width: 56, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.Theme.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let subtitle = track.subtitle {
                            Text(subtitle)
                                .font(.caption2)
                                .foregroundStyle(Color.Theme.textSecondary)
                                .lineLimit(1)
                        }
                        if player.queue.count > 1 {
                            Text("\(player.queueIndex + 1)/\(player.queue.count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Color.Theme.textSecondary)
                        }
                    }
                }

                Spacer()

                if player.queue.count > 1 {
                    Button {
                        Task { await player.previous() }
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.subheadline)
                            .foregroundStyle(player.hasPrevious
                                             ? Color.Theme.accent
                                             : Color.Theme.textSecondary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(!player.hasPrevious)
                }

                Button {
                    player.togglePlayPause()
                } label: {
                    if player.isLoading {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(Color.Theme.accent)
                            .frame(width: 32, height: 32)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .foregroundStyle(Color.Theme.accent)
                            .frame(width: 32, height: 32)
                    }
                }
                .buttonStyle(.plain)

                if player.queue.count > 1 {
                    Button {
                        Task { await player.next() }
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.subheadline)
                            .foregroundStyle(player.hasNext
                                             ? Color.Theme.accent
                                             : Color.Theme.textSecondary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(!player.hasNext)
                }

                if SongCommentsViewModel.showsCommentButton(for: track, isSignedIn: authManager.isAuthenticated) {
                    Button {
                        comments.openComposer(for: track, at: player.currentTime)
                    } label: {
                        Image(systemName: "text.bubble")
                            .font(.subheadline)
                            .foregroundStyle(Color.Theme.accent)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Comment at \(formatTimestamp(player.currentTime))")
                }

                Button {
                    Task { await player.stop() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.Theme.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close player")
            }
    }
}

// MARK: - Seek bar

/// The track's progress, draggable to seek, with a dot above it for every
/// comment. Tapping a dot shows that comment above the bar.
struct SeekBar: View {
    let currentTime: Double
    let duration: Double
    let markers: [SongComment]
    let pinnedMarkerId: Int?
    let onSeek: (Double) -> Void
    let onTapMarker: (Int) -> Void

    /// While a finger is on the bar, where it would land. Seeking on every
    /// drag tick would restart the audio dozens of times.
    @State private var scrubFraction: Double?

    private var playedFraction: Double {
        if let scrubFraction { return scrubFraction }
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(formatTimestamp(scrubFraction.map { $0 * duration } ?? currentTime))
                .frame(minWidth: 32, alignment: .trailing)
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .topLeading) {
                    // Comment dots, on their own strip above the line so they
                    // can be tapped without grabbing the scrubber.
                    ForEach(markers) { marker in
                        if let fraction = markerFraction(timestampSeconds: marker.timestampSeconds, duration: duration) {
                            Button {
                                onTapMarker(marker.id)
                            } label: {
                                Circle()
                                    .fill(Color.Theme.contrast)
                                    .frame(width: marker.id == pinnedMarkerId ? 9 : 6,
                                           height: marker.id == pinnedMarkerId ? 9 : 6)
                                    .frame(width: 22, height: 14)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .position(x: width * fraction, y: 7)
                            .accessibilityLabel("Comment at \(formatTimestamp(Double(marker.timestampSeconds))) by \(marker.username ?? "someone")")
                        }
                    }

                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.Theme.borderDefault.opacity(0.9))
                        Capsule().fill(Color.Theme.accent)
                            .frame(width: width * playedFraction)
                    }
                    .frame(height: 3)
                    .frame(height: 16)
                    .contentShape(Rectangle())
                    .offset(y: 12)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard duration > 0, width > 0 else { return }
                                scrubFraction = min(max(value.location.x / width, 0), 1)
                            }
                            .onEnded { value in
                                defer { scrubFraction = nil }
                                guard duration > 0, width > 0 else { return }
                                onSeek(min(max(value.location.x / width, 0), 1) * duration)
                            }
                    )
                }
            }
            .frame(height: 28)
            .accessibilityElement(children: .contain)
            .accessibilityValue("\(formatTimestamp(currentTime)) of \(formatTimestamp(duration))")
            Text(formatTimestamp(duration))
                .frame(minWidth: 32, alignment: .leading)
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(Color.Theme.textSecondary)
        .disabled(duration <= 0)
    }
}

// MARK: - A tapped marker's comment

private struct PinnedCommentView: View {
    let comment: SongComment
    let onJump: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("♪ \(formatTimestamp(Double(comment.timestampSeconds)))")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(Color.Theme.contrast)
                    Text(comment.username ?? "")
                        .font(.caption2.bold())
                        .foregroundStyle(Color.Theme.textBright)
                }
                Text(comment.content)
                    .font(.footnote)
                    .foregroundStyle(Color.Theme.textPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Jump", action: onJump)
                .font(.caption.bold())
                .foregroundStyle(Color.Theme.accentLight)
                .buttonStyle(.plain)
                .accessibilityLabel("Jump to \(formatTimestamp(Double(comment.timestampSeconds)))")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.caption2.bold())
                    .foregroundStyle(Color.Theme.textSecondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide comment")
        }
        .padding(10)
        .background(Color.Theme.bgInput)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Writing a comment

private struct SongCommentSheet: View {
    let composer: SongCommentsViewModel.Composer
    let comments: SongCommentsViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(composer.trackTitle)
                    .font(.subheadline)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .lineLimit(1)

                TextField("What do you hear at \(formatTimestamp(composer.seconds))?", text: $text, axis: .vertical)
                    .lineLimit(3...6)
                    .focused($focused)
                    .padding(10)
                    .background(Color.Theme.bgInput)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(Color.Theme.textPrimary)

                HStack {
                    if let error = comments.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(Color.Theme.error)
                    }
                    Spacer()
                    Text("\(trimmed.count)/\(SongCommentsAPI.maxLength)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(trimmed.count > SongCommentsAPI.maxLength
                                         ? Color.Theme.error : Color.Theme.textSecondary)
                }

                Text("It's also posted to the feed.")
                    .font(.caption)
                    .foregroundStyle(Color.Theme.textSecondary)

                Spacer()
            }
            .padding()
            .background(Color.Theme.bgSurface)
            .navigationTitle("Comment at \(formatTimestamp(composer.seconds))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if comments.isSending {
                        ProgressView()
                    } else {
                        Button("Post") {
                            Task {
                                let ok = await comments.post(
                                    content: text,
                                    at: composer.seconds,
                                    anchor: composer.anchor
                                )
                                if ok { dismiss() }
                            }
                        }
                        .disabled(trimmed.isEmpty || trimmed.count > SongCommentsAPI.maxLength)
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            comments.errorMessage = nil
            focused = true
        }
    }
}

// MARK: - Visualizer

private struct FrequencyVisualizer: View {
    let bars: [Float]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            HStack(alignment: .center, spacing: 1.5) {
                ForEach(0..<bars.count, id: \.self) { index in
                    Capsule()
                        .fill(tint)
                        .frame(height: max(2, proxy.size.height * CGFloat(bars[index])))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .animation(.linear(duration: 0.06), value: bars)
        }
    }
}
