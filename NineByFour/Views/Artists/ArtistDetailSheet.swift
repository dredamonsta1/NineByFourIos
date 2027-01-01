import SwiftUI

/// An artist's page in a sheet. Tapping an artist in its "Fans also love"
/// strip pushes that artist's page onto the same sheet; Back returns, the
/// close button shuts the whole sheet.
struct ArtistDetailSheet: View {
    let artistId: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ArtistDetailPage(artistId: artistId, onClose: { dismiss() })
                .navigationDestination(for: ArtistRoute.self) { route in
                    ArtistDetailPage(artistId: route.artistId, onClose: { dismiss() })
                }
        }
    }
}

/// A pushed artist page inside ArtistDetailSheet.
struct ArtistRoute: Hashable {
    let artistId: Int
}

private struct ArtistDetailPage: View {
    let artistId: Int
    let onClose: () -> Void
    @State private var viewModel = ArtistDetailViewModel()
    @Environment(AuthManager.self) private var authManager

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()

            if viewModel.isLoading {
                LoadingStateView()
            } else if let error = viewModel.errorMessage {
                ErrorStateView(message: error) {
                    Task { await viewModel.loadArtist(id: artistId) }
                }
            } else if let artist = viewModel.artist {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Hero image
                        CachedAsyncImage(url: artist.imageUrl?.fullImageURL, cornerRadius: 0)
                            .frame(height: 280)
                            .frame(maxWidth: .infinity)
                            .clipped()

                        VStack(alignment: .leading, spacing: 12) {
                            // Name + AKA
                            Text(artist.artistName)
                                .font(.title.bold())
                                .foregroundStyle(Color.Theme.textBright)

                            if let aka = artist.aka, !aka.isEmpty {
                                Text("AKA: \(aka)")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.Theme.textSecondary)
                            }

                            // Info chips
                            FlowLayout(spacing: 8) {
                                if let genre = artist.genre, !genre.isEmpty {
                                    InfoChip(icon: "music.note", text: genre)
                                }
                                if let place = artist.place {
                                    InfoChip(icon: "mappin", text: place)
                                }
                                // Some non-US artists carry their country
                                // as the region too; don't show it twice.
                                if let region = artist.region, !region.isEmpty, region != artist.place {
                                    InfoChip(icon: "globe", text: region)
                                }
                                if let label = artist.label, !label.isEmpty {
                                    InfoChip(icon: "building.2", text: label)
                                }
                            }

                            // Artist "world" link-outs
                            if hasWorldLinks(artist) {
                                FlowLayout(spacing: 8) {
                                    if let url = nonEmptyURL(artist.websiteUrl) {
                                        WorldLink(label: "Website", systemImage: "link", url: url)
                                    }
                                    if let url = nonEmptyURL(artist.merchUrl) {
                                        WorldLink(label: "Shop", systemImage: "bag", url: url)
                                    }
                                    if let url = nonEmptyURL(artist.newsletterUrl) {
                                        WorldLink(label: "Newsletter", systemImage: "envelope", url: url)
                                    }
                                }
                            }

                            // Clout + Top 20. Clout is how many Top 20s the artist
                            // is in, counted on the server, so it's a number to read,
                            // not a button: the way to give clout is the Top 20 button.
                            // Hidden below PublicCount.threshold: a small number
                            // reads as "nobody is here".
                            HStack(spacing: 8) {
                                if PublicCount.shows(artist.count) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "flame.fill")
                                        Text("\(artist.count ?? 0)")
                                    }
                                    .font(.subheadline.bold())
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .foregroundStyle(Color.Theme.hot)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("Clout \(artist.count ?? 0)")
                                }

                                if authManager.isAuthenticated {
                                    TopTwentyButton(viewModel: viewModel, isAuthenticated: authManager.isAuthenticated)
                                }

                                Spacer()
                            }

                            // Other artists, sideways. Above the
                            // discography so it's in view without a
                            // long scroll past every album.
                            SimilarArtistsStrip(artistId: artistId)

                            // Discography
                            if let albums = artist.albums, !albums.isEmpty {
                                Divider().background(Color.Theme.borderDefault)

                                Text("Discography")
                                    .font(.headline)
                                    .foregroundStyle(Color.Theme.textPrimary)

                                LazyVStack(spacing: 10) {
                                    ForEach(albums) { album in
                                        AlbumRow(
                                            album: album,
                                            viewModel: viewModel,
                                            authManager: authManager
                                        )
                                    }
                                }
                            }

                            // Archive.org bootlegs. Renders nothing at
                            // all for artists without recordings, which
                            // is most of them — including its own
                            // divider, so no stray rule is left behind.
                            LiveRecordingsSection(artistId: artistId)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.Theme.textSecondary)
                }
                .accessibilityLabel("Close")
            }
        }
        .task {
            await viewModel.loadArtist(id: artistId)
            if authManager.isAuthenticated {
                await viewModel.checkProfileList()
            }
        }
    }

    private func hasWorldLinks(_ artist: Artist) -> Bool {
        nonEmptyURL(artist.websiteUrl) != nil
            || nonEmptyURL(artist.merchUrl) != nil
            || nonEmptyURL(artist.newsletterUrl) != nil
    }

    private func nonEmptyURL(_ raw: String?) -> URL? {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return URL(string: raw)
    }
}

// MARK: - Top 20 pill button

private struct TopTwentyButton: View {
    @Bindable var viewModel: ArtistDetailViewModel
    let isAuthenticated: Bool

    private enum State { case add, added, full }

    private var state: State {
        if viewModel.isInProfileList { return .added }
        if viewModel.isProfileListFull { return .full }
        return .add
    }

    var body: some View {
        Button {
            guard state == .add else { return }
            Task { await viewModel.addToProfileList(isAuthenticated: isAuthenticated) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: iconName)
                Text(label)
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(background)
            .foregroundStyle(foreground)
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(strokeColor, lineWidth: state == .add ? 1 : 0)
            )
        }
        .disabled(state != .add || viewModel.isAddingToProfileList)
    }

    private var iconName: String {
        switch state {
        case .add: return "plus"
        case .added: return "checkmark"
        case .full: return "circle.slash"
        }
    }

    private var label: String {
        switch state {
        case .add: return "Top 20"
        case .added: return "In Top 20"
        case .full: return "Top 20 Full"
        }
    }

    private var background: Color {
        switch state {
        case .add: return .clear
        case .added: return Color.Theme.accent
        case .full: return Color.Theme.bgCardElevated
        }
    }

    private var foreground: Color {
        switch state {
        case .add: return Color.Theme.accent
        case .added: return .white
        case .full: return Color.Theme.textSecondary
        }
    }

    private var strokeColor: Color { Color.Theme.accent }
}

// MARK: - World link-out pill

private struct WorldLink: View {
    let label: String
    let systemImage: String
    let url: URL
    var tint: Color = Color.Theme.accent

    var body: some View {
        Link(destination: url) {
            HStack(spacing: 6) {
                Image(systemName: systemImage).font(.caption)
                Text(label).font(.caption.weight(.semibold))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.Theme.bgCardElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(tint.opacity(0.35), lineWidth: 1)
            )
            .cornerRadius(16)
        }
    }
}

// MARK: - Album Row (existing albums)

private struct AlbumRow: View {
    let album: Album
    @Bindable var viewModel: ArtistDetailViewModel
    let authManager: AuthManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                CachedAsyncImage(url: album.albumImageUrl?.fullImageURL, cornerRadius: 6)
                    .frame(width: 50, height: 50)

                VStack(alignment: .leading, spacing: 2) {
                    Text(album.albumName)
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        if let year = album.year, !year.isEmpty {
                            Text(year)
                                .font(.caption)
                                .foregroundStyle(Color.Theme.textSecondary)
                        }
                        if let certs = album.certifications, !certs.isEmpty {
                            Text(certs)
                                .font(.caption)
                                .foregroundStyle(Color.Theme.accent)
                        }
                    }
                }

                Spacer()
            }

            let hasPreview = !(album.audioCloudinaryPublicId?.isEmpty ?? true)
            // No Spotify / Apple Music link-outs: they send fans off the
            // platform (web dropped them in 9by4app #195). The one exception
            // is the credit link Apple requires beside its own samples.
            if hasPreview {
                AlbumPreviewButton(album: album)
                    .padding(.leading, 62)
            } else if let artistId = album.artistId ?? viewModel.artist?.artistId {
                // Story 47: catalog releases get Apple Music's 30s sample.
                AppleSampleButton(album: album, artistId: artistId)
                    .padding(.leading, 62)
            }

        }
        .padding(10)
        .background(Color.Theme.bgCard)
        .cornerRadius(8)
    }
}


// MARK: - Info Chip

private struct InfoChip: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.caption2)
            Text(text).font(.caption)
        }
        .foregroundStyle(Color.Theme.textSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.Theme.bgCardElevated)
        .cornerRadius(16)
    }
}

// MARK: - FlowLayout

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangeSubviews(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (positions: [CGPoint], size: CGSize) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x)
        }

        return (positions, CGSize(width: maxX, height: y + rowHeight))
    }
}
