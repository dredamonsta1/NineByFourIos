import SwiftUI

/// The top 20 of the Home ranking as a cover flow: covers tilt in 3D as they
/// move, the one in front is centred, and its name and rank sit large above.
/// Ported from the web landing wheel (9by4app #224); the rest of the ranking
/// continues in the list under it.
///
/// Swiping turns it, with the system's own scroll physics and a snap to each
/// cover. Tapping a side cover brings it to the front; tapping the front one
/// opens the artist. Turning alone opens nothing: on a phone the details are
/// a sheet, and one popping up every time the wheel stopped would fight the
/// swipe. With Reduce Motion on, the covers don't tilt or shrink.
struct Top20Wheel: View {
    let entries: [RankedEntry]
    var title: String = "Top 20 on StanBox"
    let onOpen: (Artist) -> Void

    @State private var frontId: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let card: CGFloat = 170

    private var front: RankedEntry? {
        entries.first { $0.id == frontId } ?? entries.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let front {
                headline(front)
                    .padding(.horizontal, 16)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: front.id)
            }

            GeometryReader { geo in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 14) {
                        ForEach(entries) { entry in
                            cover(entry)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $frontId, anchor: .center)
                // Lets the first and last covers reach the centre.
                .contentMargins(.horizontal, max(0, (geo.size.width - card) / 2), for: .scrollContent)
            }
            .frame(height: card + 24)

            if let front, let index = entries.firstIndex(where: { $0.id == front.id }) {
                Text(String(format: "%02d / %02d", index + 1, entries.count))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 8)
        .onChange(of: entries.map(\.id)) {
            // A new filter is a new wheel, starting at its own #1.
            frontId = entries.first?.id
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func headline(_ entry: RankedEntry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(Color.Theme.textSecondary)
            if let rank = entry.rank {
                Text(String(format: "#%02d", rank))
                    .font(.subheadline.weight(.heavy).monospacedDigit())
                    .foregroundStyle(rank == 1 ? Color.Theme.contrast : Color.Theme.textSecondary)
            }
            Text(entry.artist.artistName)
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(Color.Theme.textBright)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let genre = entry.artist.genre, !genre.isEmpty {
                Text(genre.components(separatedBy: " / ").first ?? genre)
                    .font(.caption)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func cover(_ entry: RankedEntry) -> some View {
        let isFront = entry.id == front?.id
        return Button {
            if isFront {
                onOpen(entry.artist)
            } else {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { frontId = entry.id }
            }
        } label: {
            ZStack(alignment: .topLeading) {
                art(entry.artist)
                    .frame(width: card, height: card)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isFront ? Color.Theme.contrast : .clear, lineWidth: 2)
                    )
                if entry.rank == 1 {
                    Text("#1")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Color.Theme.bgBase)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.Theme.contrast, in: Capsule())
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .scrollTransition(axis: .horizontal) { content, phase in
            content
                .rotation3DEffect(
                    .degrees(reduceMotion ? 0 : phase.value * -38),
                    axis: (x: 0, y: 1, z: 0),
                    perspective: 0.6
                )
                .scaleEffect(reduceMotion ? 1 : 1 - abs(phase.value) * 0.18)
                .opacity(1 - abs(phase.value) * 0.35)
        }
        .accessibilityLabel(
            isFront ? "Open \(entry.artist.artistName)" : "Number \(entry.rank ?? 0), \(entry.artist.artistName)"
        )
    }

    @ViewBuilder
    private func art(_ artist: Artist) -> some View {
        if let url = artist.imageUrl, let parsed = URL(string: url) {
            CachedAsyncImage(url: parsed, cornerRadius: 10)
        } else {
            Color.Theme.bgCard.overlay(
                Text(String(artist.artistName.prefix(1)))
                    .font(.largeTitle.weight(.heavy))
                    .foregroundStyle(Color.Theme.textSecondary)
            )
        }
    }
}
