import SwiftUI

/// The top of Home: artists' own releases on StanBox, one big card at a
/// time. It moves to the next card every few seconds and can be swiped.
/// "Play sample" plays the public 30s preview; tapping the rest of the card
/// opens the artist.
///
/// Only StanBox drops, never the catalog, so it's hidden until an artist
/// drops something. It stops moving on its own while one of its samples is
/// playing, and never moves on its own with Reduce Motion on.
struct StanBoxDropsBillboard: View {
    let drops: [NewRelease]
    var onOpenArtist: ((Int) -> Void)?

    @Environment(AudioPlayer.self) private var audioPlayer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0

    static let advanceEvery: Duration = .seconds(5)

    private var playingOneOfThese: Bool {
        guard let id = audioPlayer.currentTrack?.id, audioPlayer.isPlaying else { return false }
        return drops.contains { "preview-\($0.albumId)" == id }
    }

    var body: some View {
        if !drops.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(Color.Theme.contrast).frame(width: 6, height: 6)
                    Text("Out now on StanBox")
                        .font(.caption.weight(.heavy))
                        .textCase(.uppercase)
                        .foregroundStyle(Color.Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 16)

                TabView(selection: $page) {
                    ForEach(Array(drops.enumerated()), id: \.element.id) { index, drop in
                        DropCard(drop: drop) { onOpenArtist?(drop.artistId) }
                            .padding(.horizontal, 16)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 138)

                if drops.count > 1 {
                    PageDots(count: drops.count, page: page)
                }
            }
            .padding(.vertical, 6)
            // Restarts after every page change, a swipe included, so a card
            // always gets its full time on screen.
            .task(id: TimerKey(page: page, paused: reduceMotion || playingOneOfThese, count: drops.count)) {
                guard drops.count > 1, !reduceMotion, !playingOneOfThese else { return }
                try? await Task.sleep(for: Self.advanceEvery)
                guard !Task.isCancelled else { return }
                withAnimation { page = Self.nextPage(after: page, count: drops.count) }
            }
            .onChange(of: drops.count) {
                if page >= drops.count { page = 0 }
            }
        }
    }

    nonisolated static func nextPage(after page: Int, count: Int) -> Int {
        count > 0 ? (page + 1) % count : 0
    }

    private struct TimerKey: Equatable {
        let page: Int
        let paused: Bool
        let count: Int
    }
}

private struct DropCard: View {
    let drop: NewRelease
    let onOpenArtist: () -> Void

    private var typeText: String {
        switch drop.releaseType?.lowercased() {
        case "ep": return "EP"
        case "single": return "Single"
        default: return "Album"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            CachedAsyncImage(url: drop.albumImageUrl?.fullImageURL, cornerRadius: 10)
                .frame(width: 112, height: 112)
                .clipped()
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(typeText.uppercased())
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Color.Theme.contrast)
                    Text(drop.albumName)
                        .font(.headline)
                        .foregroundStyle(Color.Theme.textBright)
                        .lineLimit(2)
                    Text(drop.artistName)
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(drop.albumName) by \(drop.artistName), \(typeText)")
                .accessibilityHint("Opens the artist")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onOpenArtist() }

                AlbumPreviewButton(
                    album: Album(albumId: drop.albumId, artistId: drop.artistId,
                                 albumName: drop.albumName, albumImageUrl: drop.albumImageUrl),
                    prominent: true
                )
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.Theme.bgCard))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        // The sample button keeps its own tap; anywhere else opens the artist.
        .onTapGesture(perform: onOpenArtist)
    }
}

private struct PageDots: View {
    let count: Int
    let page: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == page ? Color.Theme.contrast : Color.Theme.borderDefault)
                    .frame(width: i == page ? 16 : 6, height: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("Release \(page + 1) of \(count)")
    }
}
