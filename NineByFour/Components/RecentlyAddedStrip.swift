import SwiftUI

/// The newest artists on StanBox as a sideways strip on Home (Story 13),
/// from GET /artists/recent. A new artist has no clout, so the ranking files
/// them in the A-Z tail behind 112k others; this is how browsing reaches
/// them. Sits between the wheel and #21, since the list below loads forever
/// and anything under it would never come into view. Hidden when empty.
struct RecentlyAddedStrip: View {
    let artists: [Artist]
    let onOpen: (Int) -> Void

    private static let size: CGFloat = 72

    var body: some View {
        if !artists.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Recently added")
                        .font(.caption.weight(.heavy))
                        .textCase(.uppercase)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .accessibilityAddTraits(.isHeader)
                    Text("New to StanBox. Add them to your Top 20 to rank them.")
                        .font(.caption2)
                        .foregroundStyle(Color.Theme.textSecondary.opacity(0.8))
                }
                .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(artists) { artist in
                            tile(artist)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.Theme.borderDefault).frame(height: 1).padding(.horizontal, 16)
            }
        }
    }

    private func tile(_ artist: Artist) -> some View {
        Button { onOpen(artist.artistId) } label: {
            VStack(spacing: 4) {
                CachedAsyncImage(url: artist.imageUrl?.fullImageURL, cornerRadius: 8)
                    .frame(width: Self.size, height: Self.size)
                    .clipped()
                    .overlay(alignment: .bottomLeading) {
                        Text("New")
                            .font(.system(size: 9, weight: .heavy))
                            .textCase(.uppercase)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.Theme.contrast))
                            .foregroundStyle(Color.Theme.bgBase)
                            .padding(4)
                    }
                Text(artist.artistName)
                    .font(.caption2)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .lineLimit(1)
                    .frame(width: Self.size)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(artist.artistName), recently added")
    }
}
