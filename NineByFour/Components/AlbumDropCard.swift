import SwiftUI

/// An artist's album drop in the feed (Story 49, post_type "album").
///
/// Everyone sees these, signed in or not. The preview plays the artist's own
/// StanBox audio (a drop is only posted once it has some). Buying and Top 20
/// live on the artist sheet, so "View" opens that instead of repeating them.
/// No report/delete menu: the server's report and delete routes don't know
/// album posts, and blocking the artist already hides them.
struct AlbumDropCard: View {
    let post: FeedPost
    var onOpenArtist: ((Int) -> Void)?

    private var noun: String { FeedReleaseNoun.noun(for: post.releaseType) }
    private var album: Album {
        Album(
            albumId: post.albumId ?? post.id,
            artistId: post.artistId,
            albumName: post.albumName ?? "Untitled",
            albumImageUrl: post.albumImageUrl
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                (Text(post.artistName ?? "An artist").bold().foregroundColor(Color.Theme.textBright)
                    + Text(" dropped a new \(noun)").foregroundColor(Color.Theme.textSecondary))
                    .font(.subheadline)
                    .lineLimit(2)
                if post.isFanDrop == true {
                    Text("In your Top 20")
                        .font(.caption2.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(Color.Theme.accentLight)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(Capsule().stroke(Color.Theme.accent, lineWidth: 1))
                }
                Spacer(minLength: 4)
                Text(post.createdAt.toDate()?.relativeString() ?? "")
                    .font(.caption)
                    .foregroundStyle(Color.Theme.textSecondary)
            }

            HStack(alignment: .top, spacing: 12) {
                CachedAsyncImage(url: post.albumImageUrl?.fullImageURL, cornerRadius: 8)
                    .frame(width: 110, height: 110)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 6) {
                    Text(post.albumName ?? "Untitled")
                        .font(.headline)
                        .foregroundStyle(Color.Theme.textBright)
                        .lineLimit(3)
                    Text(post.artistName ?? "")
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textSecondary)

                    HStack(spacing: 8) {
                        AlbumPreviewButton(album: album)
                        if let artistId = post.artistId {
                            Button("View \(noun)") { onOpenArtist?(artistId) }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.Theme.textBright)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.Theme.borderDefault))
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
        // No card: same flat shell as FeedPostCard; FeedTab draws the lines.
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(post.artistName ?? "An artist") dropped \(post.albumName ?? "a new \(noun)")")
    }
}

/// "album", "EP" or "single" for a release_type.
enum FeedReleaseNoun {
    static func noun(for releaseType: String?) -> String {
        switch releaseType?.lowercased() {
        case "ep": return "EP"
        case "single": return "single"
        default: return "album"
        }
    }
}
