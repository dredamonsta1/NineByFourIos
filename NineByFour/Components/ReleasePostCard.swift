import SwiftUI

/// A catalog new release in the feed (Story 49, post_type "release", merged
/// in by FeedMerge). Compact on purpose: a drop is the artist talking; this
/// is StanBox noting something came out, and it shouldn't crowd fans' posts.
///
/// The sample is Apple Music's, with the credit link Apple's terms require
/// (AppleSampleButton). Never Deezer on iOS.
struct ReleasePostCard: View {
    let post: FeedPost
    var onOpenArtist: ((Int) -> Void)?

    private var noun: String { FeedReleaseNoun.noun(for: post.releaseType) }

    private var dayText: String {
        guard let date = FeedMerge.noon(of: post.releaseDate) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            CachedAsyncImage(url: post.albumImageUrl?.fullImageURL, cornerRadius: 6)
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("New \(noun) · \(dayText)")
                    .font(.caption2.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.Theme.textSecondary)
                Text(post.albumName ?? "Untitled")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.Theme.textBright)
                    .lineLimit(1)
                Text(post.artistName ?? "")
                    .font(.caption)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if let artistId = post.artistId {
                        AppleSampleButton(
                            album: Album(
                                albumId: post.albumId ?? post.id,
                                artistId: artistId,
                                albumName: post.albumName ?? "",
                                albumImageUrl: post.albumImageUrl
                            ),
                            artistId: artistId
                        )
                        Button("View \(noun)") { onOpenArtist?(artistId) }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.Theme.textBright)
                            .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.Theme.bgCard.opacity(0.7))
        .cornerRadius(10)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("New \(noun): \(post.albumName ?? "") by \(post.artistName ?? "")")
    }
}
