import SwiftUI

/// "Fans also love" on the artist page: a sideways row of artists other stans
/// put in the same Top 20s, or with a similar sound when too few have
/// (SimilarArtistsViewModel). Tapping one opens their page on the same sheet.
/// Renders nothing, divider included, when there's no one to show.
struct SimilarArtistsStrip: View {
    let artistId: Int

    @State private var viewModel = SimilarArtistsViewModel()

    private static let size: CGFloat = 96

    var body: some View {
        // A VStack, not a Group: a Group with nothing in it has no view for
        // .task to run on, so the strip would never load.
        VStack(alignment: .leading, spacing: 0) {
            if !viewModel.artists.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Divider().background(Color.Theme.borderDefault)

                    Text(viewModel.title)
                        .font(.headline)
                        .foregroundStyle(Color.Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)

                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 12) {
                            ForEach(viewModel.artists) { artist in
                                tile(artist)
                            }
                        }
                        // Lets the row run to the screen edge while its
                        // first tile lines up with the text above.
                        .padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)
                }
            }
        }
        .task(id: artistId) { await viewModel.load(artistId: artistId) }
    }

    private func tile(_ artist: SimilarArtist) -> some View {
        let reason = SimilarArtistsViewModel.reason(for: artist)
        return NavigationLink(value: ArtistRoute(artistId: artist.artistId)) {
            VStack(alignment: .leading, spacing: 4) {
                CachedAsyncImage(url: artist.imageUrl?.fullImageURL, cornerRadius: 8)
                    .frame(width: Self.size, height: Self.size)
                    .clipped()
                Text(artist.artistName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.Theme.textPrimary)
                    .lineLimit(1)
                if let reason {
                    Text(reason)
                        .font(.caption2)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(width: Self.size, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([artist.artistName, reason].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Opens their page")
    }
}
