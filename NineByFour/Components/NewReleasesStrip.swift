import SwiftUI

/// New releases as one sideways-scrolling strip at the top of the feed
/// (Story 49), from GET /albums/new-releases: artists' StanBox drops first,
/// then catalog albums and EPs. It scrolls away with the posts, so releases
/// don't each take a post's place. Hidden when there's nothing.
struct NewReleasesStrip: View {
    let releases: [NewRelease]
    var onOpenArtist: ((Int) -> Void)?

    var body: some View {
        if !releases.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("New releases")
                    .font(.caption.weight(.heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .accessibilityAddTraits(.isHeader)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(releases) { release in
                            NewReleaseTile(release: release) { onOpenArtist?(release.artistId) }
                        }
                    }
                }
            }
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.Theme.borderDefault).frame(height: 1)
            }
        }
    }
}

private struct NewReleaseTile: View {
    let release: NewRelease
    let onTap: () -> Void

    private static let size: CGFloat = 100

    private var dateText: String {
        if let date = release.shownDate() {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return release.year.map(String.init) ?? ""
    }

    private var typeText: String? {
        switch release.releaseType?.lowercased() {
        case "ep": return "EP"
        case "single": return "Single"
        default: return nil
        }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                CachedAsyncImage(url: release.albumImageUrl?.fullImageURL, cornerRadius: 6)
                    .frame(width: Self.size, height: Self.size)
                    .clipped()
                    .overlay(alignment: .topLeading) {
                        if release.onStanbox == true {
                            Text("On StanBox")
                                .font(.system(size: 9, weight: .heavy))
                                .textCase(.uppercase)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.Theme.accent))
                                .foregroundStyle(Color.Theme.textBright)
                                .padding(5)
                        }
                    }
                Text(release.albumName)
                    .font(.caption.bold())
                    .foregroundStyle(Color.Theme.textBright)
                    .lineLimit(1)
                Text(release.artistName)
                    .font(.caption2)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(dateText)
                    if let typeText {
                        Text(typeText)
                            .padding(.horizontal, 4)
                            .overlay(Capsule().stroke(Color.Theme.borderDefault, lineWidth: 1))
                    }
                }
                .font(.caption2)
                .foregroundStyle(Color.Theme.textSecondary)
            }
            .frame(width: Self.size, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(release.albumName) by \(release.artistName)\(typeText.map { ", \($0)" } ?? ""), \(dateText)")
        .accessibilityHint("Opens the artist")
    }
}
