import SwiftUI

struct FeedPostCard: View {
    let post: FeedPost
    let currentUserId: Int?
    var onTapUsername: ((Int) -> Void)?
    var onDelete: (() -> Void)?
    /// Called after a successful block so the feed can drop the post without
    /// waiting for a refresh. Seeing the post you just blocked still sitting
    /// there reads as the block having failed.
    var onBlocked: ((Int) -> Void)?
    /// #bars annotations (Story 50): open the song's lyrics, or the #bars list.
    var onOpenLyrics: ((Int) -> Void)?
    var onOpenBars: (() -> Void)?
    /// Opens a Bar of the week prompt.
    var onOpenPrompt: ((Int) -> Void)?
    /// A song comment's card opens the song's artist.
    var onOpenArtist: ((Int) -> Void)?

    @State private var showReport = false
    @State private var showBlockConfirm = false
    @State private var isBlocking = false

    var body: some View {
        cardBody
            .sheet(isPresented: $showReport) {
                ReportSheet(
                    targetType: post.postType.rawValue == "text" ? "post" : "\(post.postType.rawValue)_post",
                    targetId: post.id,
                    reportedUserId: post.userId,
                    preview: post.content ?? post.caption
                )
            }
            .confirmationDialog(
                "Block \(post.username ?? "this user")?",
                isPresented: $showBlockConfirm,
                titleVisibility: .visible
            ) {
                Button("Block", role: .destructive) {
                    Task { await block() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You won't see their posts and they won't be able to message you. They aren't told.")
            }
    }

    private func block() async {
        guard !isBlocking else { return }
        isBlocking = true
        do {
            try await APIClient.shared.requestVoid(endpoint: .blockUser(userId: post.userId))
            onBlocked?(post.userId)
        } catch {
            // Deliberately quiet. A failed block is retryable from the same
            // menu, and an alert here would sit on top of the content the user
            // is trying to get away from.
        }
        isBlocking = false
    }

    // The author's photo, or the generic icon when they haven't set one.
    // Agents keep their chip icon so they never pass for a person.
    @ViewBuilder
    private var authorAvatar: some View {
        if post.isAgentPost == true {
            Image(systemName: "cpu.fill")
                .font(.title2)
                .foregroundStyle(Color.Theme.textSecondary)
        } else if let image = post.profileImage, !image.isEmpty {
            UserAvatar(imagePath: image, name: post.username, size: 32)
        } else {
            Image(systemName: "person.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.Theme.accent)
        }
    }

    // "2h ago", plus "· 1,250 followers" once the author passes the public
    // threshold. Agents have no followers to show.
    private var headerSubtitle: String {
        let time = post.createdAt.toDate()?.relativeString() ?? ""
        guard post.isAgentPost != true, PublicCount.shows(post.followerCount),
              let followers = post.followerCount else { return time }
        return "\(time) · \(followers.formatted()) followers"
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack {
                authorAvatar

                VStack(alignment: .leading, spacing: 2) {
                    Button {
                        onTapUsername?(post.userId)
                    } label: {
                        Text(post.username ?? "Unknown")
                            .font(.subheadline.bold())
                            .foregroundStyle(Color.Theme.accent)
                    }

                    Text(headerSubtitle)
                        .font(.caption2)
                        .foregroundStyle(Color.Theme.textSecondary)
                }

                Spacer()

                if post.isAgentPost == true {
                    Text("Agent")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.Theme.borderDefault)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .clipShape(Capsule())
                }

                // App Store Guideline 1.2: content-level report and block must
                // be reachable from the content itself. A reviewer looks for
                // this menu; burying it in settings does not satisfy the rule.
                Menu {
                    if post.userId == currentUserId {
                        Button(role: .destructive) {
                            onDelete?()
                        } label: {
                            Label("Delete post", systemImage: "trash")
                        }
                    } else {
                        Button {
                            showReport = true
                        } label: {
                            Label("Report post", systemImage: "flag")
                        }
                        Button(role: .destructive) {
                            showBlockConfirm = true
                        } label: {
                            Label("Block \(post.username ?? "this user")", systemImage: "hand.raised")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .disabled(isBlocking)
            }

            // Content based on type
            switch post.postType {
            case .text:
                if let annotation = post.lyricAnnotation {
                    // Drawn as a card in place of its text, which says the
                    // same thing for builds without it.
                    LyricAnnotationCard(
                        annotation: annotation,
                        currentUserId: currentUserId,
                        onOpenSong: onOpenLyrics,
                        onOpenBars: onOpenBars,
                        onOpenPrompt: onOpenPrompt
                    )
                } else if let prompt = post.barPrompt {
                    BarPromptCard(prompt: prompt, onOpen: onOpenPrompt)
                } else {
                    if let content = post.content, !content.isEmpty {
                        Text(content)
                            .font(.body)
                            .foregroundStyle(Color.Theme.textPrimary)
                    }
                    // A comment left from the player: the text says
                    // "commented on “X” at 1:23", the card shows what was said.
                    if let embed = post.songCommentEmbed {
                        SongCommentCard(embed: embed, onOpenArtist: onOpenArtist)
                    }
                }

            case .image:
                if let imageUrl = post.imageUrl {
                    CachedAsyncImage(url: imageUrl.fullImageURL, cornerRadius: 10)
                        .frame(maxWidth: .infinity)
                        .frame(height: 240)
                        .clipped()
                }
                if let caption = post.caption, !caption.isEmpty {
                    Text(caption)
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textPrimary)
                }

            case .video:
                // Uploaded video, played natively. This used to handle only
                // YouTube links, so uploads showed nothing on iPhone.
                if let url = URL(string: post.playbackUrl ?? post.videoUrl ?? "") {
                    PlatformVideoPlayer(url: url)
                        .frame(height: 220)
                        .cornerRadius(10)
                }
                if let caption = post.caption, !caption.isEmpty {
                    Text(caption)
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textPrimary)
                }

            case .music:
                MusicPostContent(post: post)
            case .album:
                // FeedTab renders these with AlbumDropCard.
                EmptyView()
            }

            // Verdict badges
            let verifiedCount = post.verifiedCount ?? 0
            let disputedCount = post.disputedCount ?? 0
            if verifiedCount > 0 || disputedCount > 0 {
                HStack(spacing: 8) {
                    if verifiedCount > 0 {
                        Label("\(verifiedCount) Verified", systemImage: "checkmark.seal.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(.green)
                    }
                    if disputedCount > 0 {
                        Label("\(disputedCount) Disputed", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(.orange)
                    }
                }
            }

            // Provenance links for agent posts
            if post.isAgentPost == true, let urls = post.provenanceUrls, !urls.isEmpty {
                HStack(spacing: 6) {
                    Text("Sources:")
                        .font(.caption2)
                        .foregroundStyle(Color.Theme.textSecondary)
                    ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                        if let link = URL(string: url) {
                            Link("[\(index + 1)]", destination: link)
                                .font(.caption2)
                                .foregroundStyle(Color.Theme.accent)
                        }
                    }
                }
            }
        }
        // No card: the feed is one continuous stream and FeedTab draws a
        // hairline between posts, like X and Threads.
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

// MARK: - Music Post Content

private struct MusicPostContent: View {
    let post: FeedPost
    @Environment(AudioPlayer.self) private var audioPlayer

    private var isActive: Bool {
        audioPlayer.currentTrack?.id == "feed-post-\(post.id)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title = post.musicTitle, !title.isEmpty {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.Theme.textPrimary)
            }

            // Prefer in-app playback when audioUrl is present (raw playable
            // file hosted on Cloudinary etc). Fall back to the platform deep
            // link via streamUrl for posts that only reference Spotify /
            // SoundCloud / Apple Music.
            if let audioUrl = post.audioUrl, !audioUrl.isEmpty {
                Button {
                    if isActive {
                        audioPlayer.togglePlayPause()
                    } else {
                        Task { await audioPlayer.play(post: post) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isActive && audioPlayer.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title3)
                        Text(isActive
                             ? (audioPlayer.isPlaying ? "Playing…" : "Paused")
                             : "Play")
                            .font(.subheadline.bold())
                        Spacer()
                        if isActive && audioPlayer.isLoading {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(Color.Theme.accent)
                        }
                    }
                    .padding(12)
                    .background(Color.Theme.bgInput)
                    .foregroundStyle(Color.Theme.accent)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.Theme.borderDefault, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            } else if let streamUrl = post.streamUrl, let url = URL(string: streamUrl) {
                Link(destination: url) {
                    HStack(spacing: 8) {
                        Image(systemName: platformIcon(for: post.platform))
                            .font(.title3)
                        Text("Listen on \(platformName(for: post.platform))")
                            .font(.subheadline.bold())
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                    }
                    .padding(12)
                    .background(Color.Theme.bgInput)
                    .foregroundStyle(Color.Theme.accent)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.Theme.borderDefault, lineWidth: 1)
                    )
                }
            }

            if let caption = post.caption, !caption.isEmpty {
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(Color.Theme.textPrimary)
            }
        }
    }

    private func platformName(for platform: String?) -> String {
        switch platform?.lowercased() {
        case "spotify": return "Spotify"
        case "soundcloud": return "SoundCloud"
        case "apple": return "Apple Music"
        default: return "streaming"
        }
    }

    private func platformIcon(for platform: String?) -> String {
        switch platform?.lowercased() {
        case "spotify": return "music.note"
        case "soundcloud": return "waveform"
        case "apple": return "music.note.list"
        default: return "music.note"
        }
    }
}
