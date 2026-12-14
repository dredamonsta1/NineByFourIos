import SwiftUI

/// The song a timestamped comment was left on, drawn under the comment's
/// feed post ("commented on “X” at 1:23"): cover, the timestamp, the comment,
/// and the album and artist. Tapping it opens the artist, as on the web.
struct SongCommentCard: View {
    let embed: SongCommentEmbed
    var onOpenArtist: ((Int) -> Void)?

    var body: some View {
        Button {
            if let artistId = embed.artistId { onOpenArtist?(artistId) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                CachedAsyncImage(url: embed.albumImageUrl?.fullImageURL, cornerRadius: 6)
                    .frame(width: 56, height: 56)
                    .clipped()

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("♪ \(formatTimestamp(Double(embed.timestampSeconds)))")
                            .font(.caption2.bold().monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .foregroundStyle(Color.Theme.bgBase)
                            .background(Color.Theme.contrast)
                            .clipShape(Capsule())
                        if let title = embed.trackTitle {
                            Text(title)
                                .font(.caption.bold())
                                .foregroundStyle(Color.Theme.textBright)
                                .lineLimit(1)
                        }
                    }
                    Text(embed.content)
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let albumLine {
                        Text(albumLine)
                            .font(.caption)
                            .foregroundStyle(Color.Theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.Theme.bgInput)
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.Theme.contrast).frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(embed.artistId == nil || onOpenArtist == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(embed.artistId == nil ? "" : "Opens the artist")
    }

    private var albumLine: String? {
        let parts = [embed.albumName, embed.artistName].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
