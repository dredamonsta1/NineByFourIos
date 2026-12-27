import Foundation
import Observation

@Observable
final class FeedViewModel {
    var posts: [FeedPost] = []
    /// New releases for the strip at the top of the feed (Story 49): StanBox
    /// drops first, then catalog albums and EPs. Not posts.
    var newReleases: [NewRelease] = []
    var isLoading = false
    var errorMessage: String?
    var newPostContent = ""

    // #bars (Story 50): a text post with the tag is a note on one line of a
    // song, picked in the composer.
    var barsSong: LyricSong?
    var barsLineIndex: Int?
    var barsLineText: String?

    var isBarsPost: Bool { Bars.hasTag(newPostContent) }
    var barsNote: String { Bars.note(from: newPostContent) }

    /// Whether Post is enabled for the text form.
    var canPostText: Bool {
        if isBarsPost {
            let note = barsNote
            return barsSong != nil && barsLineIndex != nil && !note.isEmpty && note.count <= Bars.maxNoteLength
        }
        return !newPostContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func clearBarsPick() {
        barsSong = nil
        barsLineIndex = nil
        barsLineText = nil
    }

    // Music post creation state
    var musicTitle = ""
    var musicStreamUrl = ""
    var musicCaption = ""

    // Video post creation state
    var videoTitle = ""
    var videoCaption = ""
    var isMusicVideo = false
    var isPostingVideo = false

    // Photo post creation state
    var photoCaption = ""
    var isPostingPhoto = false

    /// Asks for album drops (Story 49). The server leaves them out unless
    /// asked, because builds before this one can't decode them.
    static let includeAlbums = [URLQueryItem(name: "include", value: "album")]

    /// Loads the feed: GET /feed signed in, GET /feed/public signed out (bot
    /// posts and album drops; fans' posts stay behind sign-in), plus the new
    /// releases strip. If releases fail to load, the feed still shows and the
    /// strip just hides; they're extra.
    @MainActor
    func loadFeed(signedIn: Bool = true) async {
        isLoading = true
        errorMessage = nil

        do {
            async let releases = Self.fetchNewReleases()
            let feed: LossyArray<FeedPost> = try await APIClient.shared.request(
                endpoint: signedIn ? .feed : .publicFeed,
                queryItems: Self.includeAlbums
            )
            posts = feed.elements
            newReleases = await releases
        } catch let error as APIError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "Failed to load feed."
        }

        isLoading = false
    }

    private static func fetchNewReleases() async -> [NewRelease] {
        let rows: LossyArray<NewRelease>? = try? await APIClient.shared.request(endpoint: .newReleases)
        return rows?.elements ?? []
    }

    @MainActor
    func createTextPost() async -> Bool {
        guard canPostText else { return false }
        if isBarsPost { return await createBarsPost() }

        do {
            let body = TextPostBody(content: newPostContent)
            let _: FeedPost = try await APIClient.shared.request(
                endpoint: .feedText,
                body: body
            )
            newPostContent = ""
            await loadFeed()
            return true
        } catch let APIError.forbidden(message?) where !message.isEmpty {
            // e.g. a new account: "Add 3 more artists to your Top 20 to post
            // and go live." (Story 48)
            errorMessage = message
            return false
        } catch {
            errorMessage = "Failed to create post."
            return false
        }
    }

    /// Posts the note as an annotation; the server writes the feed post
    /// (`#bars “line” — note`) alongside it.
    @MainActor
    private func createBarsPost() async -> Bool {
        guard let song = barsSong, let line = barsLineIndex else { return false }
        do {
            let _: LyricAnnotation = try await APIClient.shared.request(
                endpoint: .annotateLine(trackId: song.trackId),
                body: AnnotateLineBody(lineIndex: line, body: barsNote)
            )
            newPostContent = ""
            clearBarsPick()
            await loadFeed()
            return true
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "Failed to post."
            return false
        } catch {
            errorMessage = "Failed to post."
            return false
        }
    }

    @MainActor
    func createMusicPost() async -> Bool {
        let trimmedUrl = musicStreamUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUrl.isEmpty else { return false }

        do {
            let body = MusicPostBody(
                streamUrl: trimmedUrl,
                title: musicTitle.isEmpty ? nil : musicTitle,
                caption: musicCaption.isEmpty ? nil : musicCaption
            )
            let _: FeedPost = try await APIClient.shared.request(
                endpoint: .feedMusic,
                body: body
            )
            musicTitle = ""
            musicStreamUrl = ""
            musicCaption = ""
            await loadFeed()
            return true
        } catch let APIError.forbidden(message?) where !message.isEmpty {
            errorMessage = message
            return false
        } catch {
            errorMessage = "Failed to share music."
            return false
        }
    }

    /// Posts a photo, from the library or the camera, with an optional
    /// caption. Re-encodes it first (see PhotoExport): the server takes JPEG,
    /// PNG or GIF up to 5 MB, and iPhone photos are HEIC.
    @MainActor
    func createPhotoPost(imageData: Data) async -> Bool {
        isPostingPhoto = true
        errorMessage = nil
        defer { isPostingPhoto = false }

        do {
            let jpeg = try PhotoExport.jpeg(from: imageData)
            var formData = MultipartFormData()
            formData.addFile(named: "image", fileName: "photo.jpg", mimeType: "image/jpeg", data: jpeg)
            let caption = photoCaption.trimmingCharacters(in: .whitespacesAndNewlines)
            if !caption.isEmpty { formData.addField(named: "caption", value: caption) }

            let _: UploadedPost = try await APIClient.shared.upload(endpoint: .feedImage, formData: formData)
            photoCaption = ""
            await loadFeed()
            return true
        } catch let error as PhotoExportError {
            errorMessage = error.errorDescription
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "Failed to post photo."
        } catch {
            errorMessage = "Failed to post photo."
        }
        return false
    }

    /// Uploads a video file. Re-encodes it to MP4 first (see VideoExport),
    /// so the file sent is always H.264 regardless of what the camera wrote.
    @MainActor
    func createVideoPost(fileURL: URL) async -> Bool {
        isPostingVideo = true
        errorMessage = nil
        defer { isPostingVideo = false }

        do {
            let mp4 = try await VideoExport.mp4(from: fileURL)
            defer { try? FileManager.default.removeItem(at: mp4) }
            let data = try Data(contentsOf: mp4)

            var formData = MultipartFormData()
            formData.addFile(named: "video", fileName: "video.mp4", mimeType: "video/mp4", data: data)
            let title = videoTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty { formData.addField(named: "title", value: String(title.prefix(120))) }
            let caption = videoCaption.trimmingCharacters(in: .whitespacesAndNewlines)
            if !caption.isEmpty { formData.addField(named: "caption", value: caption) }
            formData.addField(named: "content_type", value: isMusicVideo ? "Music Video" : "Video")

            let _: UploadedPost = try await APIClient.shared.upload(endpoint: .feedVideo, formData: formData)
            videoTitle = ""
            videoCaption = ""
            isMusicVideo = false
            await loadFeed()
            return true
        } catch let error as VideoExportError {
            errorMessage = error.errorDescription
        } catch let error as APIError {
            errorMessage = error.errorDescription ?? "Failed to post video."
        } catch {
            errorMessage = "Failed to post video."
        }
        return false
    }

    @MainActor
    /// Drops every post by a blocked user from the in-memory feed.
    ///
    /// The server already filters them, but only on the next fetch. Leaving
    /// the posts on screen until a refresh reads as the block having failed,
    /// which is the worst possible impression for a control someone reaches
    /// for when they are upset.
    func removePosts(byUserId userId: Int) {
        posts.removeAll { $0.userId == userId }
    }

    func deletePost(type: String, id: Int) async {
        do {
            try await APIClient.shared.requestVoid(endpoint: .deleteFeedPost(type: type, id: id))
            // Ids are per type, so match both, or an album post that
            // happens to share the id disappears too.
            posts.removeAll { $0.id == id && $0.postType.rawValue == type }
        } catch {
            errorMessage = "Failed to delete post."
        }
    }
}

/// The upload's response is only checked for success; the feed reloads after.
private struct UploadedPost: Decodable {}

private struct TextPostBody: Encodable {
    let content: String
}

private struct MusicPostBody: Encodable {
    let streamUrl: String
    let title: String?
    let caption: String?

    enum CodingKeys: String, CodingKey {
        case streamUrl = "streamUrl"
        case title
        case caption
    }
}
