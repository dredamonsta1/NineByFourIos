import SwiftUI

struct HomeTab: View {
    @State private var viewModel = ArtistListViewModel()
    @State private var selectedArtistId: Int?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.Theme.bgBase.ignoresSafeArea()

                if viewModel.isLoading && viewModel.artists.isEmpty {
                    LoadingStateView()
                } else if let error = viewModel.errorMessage, viewModel.artists.isEmpty {
                    ErrorStateView(message: error) {
                        Task { await viewModel.loadArtists() }
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            StanBoxDropsBillboard(drops: viewModel.drops) { id in
                                selectedArtistId = id
                            }
                            .padding(.bottom, 8)

                            SearchBar(text: $viewModel.searchText)
                                .padding(.horizontal, 16)
                                .onChange(of: viewModel.searchText) {
                                    Task { await viewModel.search() }
                                }

                            // The feedback loop, not a convenience. Tap a
                            // genre, watch the ranking change.
                            FilterPills(selection: $viewModel.filter) { filter in
                                Task { await viewModel.apply(filter: filter) }
                            }
                            .padding(.bottom, 6)

                            if viewModel.artists.isEmpty && !viewModel.isLoading {
                                Text("Nothing here yet. Try another filter.")
                                    .font(.footnote)
                                    .foregroundStyle(Color.Theme.textSecondary)
                                    .padding(.top, 40)
                            }

                            if isSearching {
                                // A search result isn't a ranking: plain
                                // list, no wheel.
                                ForEach(Array(viewModel.artists.enumerated()), id: \.element.id) { index, artist in
                                    row(rank: index + 1, artist: artist)
                                }
                            } else {
                                let ranking = HomeRanking(artists: viewModel.artists)

                                // #1-20 on the wheel, #21 onward in the list
                                // under it (matches the web landing).
                                if !ranking.wheel.isEmpty {
                                    Top20Wheel(entries: ranking.wheel, title: wheelTitle) { artist in
                                        selectedArtistId = artist.artistId
                                    }
                                    .padding(.bottom, 4)
                                }

                                RecentlyAddedStrip(artists: viewModel.recent) { id in
                                    selectedArtistId = id
                                }

                                ForEach(ranking.ranked) { entry in
                                    row(rank: entry.rank, artist: entry.artist)
                                }

                                if !ranking.unranked.isEmpty {
                                    notRankedBreak
                                    ForEach(ranking.unranked) { entry in
                                        row(rank: nil, artist: entry.artist)
                                    }
                                }
                            }

                            // Loads the next page while it's on screen. A
                            // marker rather than "the last row appeared":
                            // a page is 20 artists, so the whole first page
                            // goes on the wheel and no list row ever appears.
                            // Re-runs as the list grows, in case one page
                            // still doesn't push it off screen.
                            if viewModel.hasMore && !viewModel.artists.isEmpty {
                                ProgressView()
                                    .tint(Color.Theme.textSecondary)
                                    .padding(.vertical, 16)
                                    .task(id: viewModel.artists.count) {
                                        await viewModel.loadMore()
                                    }
                            }
                        }
                        .padding(.bottom, 16)
                    }
                    .refreshable {
                        async let list: Void = viewModel.loadArtists()
                        async let recent: Void = viewModel.loadRecent()
                        async let drops: Void = viewModel.loadDrops()
                        _ = await (list, recent, drops)
                    }
                }
            }
            // Only the StanBox wordmark up top: no large "Rankings" heading.
            // The title stays for VoiceOver; inline mode lets the wordmark
            // (a principal toolbar item) take its place.
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
            .brandedNavBar()
            .toolbarColorScheme(.dark, for: .navigationBar)
            .sheet(item: Binding(
                get: { selectedArtistId.map { SheetItem(id: $0) } },
                set: { selectedArtistId = $0?.id }
            )) { item in
                ArtistDetailSheet(artistId: item.id)
            }
        }
        .task {
            if viewModel.artists.isEmpty {
                async let list: Void = viewModel.loadArtists()
                async let recent: Void = viewModel.loadRecent()
                async let drops: Void = viewModel.loadDrops()
                _ = await (list, recent, drops)
            }
        }
    }
}

extension HomeTab {
    private var isSearching: Bool {
        !viewModel.searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var wheelTitle: String {
        switch viewModel.filter {
        case .all: return "Top 20 on StanBox"
        case .genre(let g): return "Top 20 · \(g)"
        case .region(let r): return "Top 20 · \(r)"
        }
    }

    private func row(rank: Int?, artist: Artist) -> some View {
        RankedArtistRow(rank: rank, artist: artist) {
            selectedArtistId = artist.artistId
        }
        .padding(.horizontal, 4)
    }

    private var notRankedBreak: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("NOT RANKED YET")
                .font(.caption.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(Color.Theme.textPrimary)
            Text("A–Z · add them to your Top 20 to rank them")
                .font(.caption2)
                .foregroundStyle(Color.Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.Theme.borderDefault).frame(height: 1).padding(.horizontal, 16)
        }
    }
}

private struct SheetItem: Identifiable {
    let id: Int
}
