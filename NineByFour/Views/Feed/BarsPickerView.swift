import SwiftUI

/// The #bars picker in the composer (Story 50): choose a song (only songs
/// whose artist added lyrics), then the line the post is about.
struct BarsPickerView: View {
    @Bindable var viewModel: FeedViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let song = viewModel.barsSong {
                LinePicker(song: song, viewModel: viewModel)
            } else {
                SongSearch { viewModel.barsSong = $0 }
            }
        }
        .padding(12)
        .background(Color.Theme.bgInput)
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.Theme.borderDefault, lineWidth: 1))
    }
}

private struct PickerLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption.bold())
            .textCase(.uppercase)
            .foregroundStyle(Color.Theme.textSecondary)
    }
}

private struct SongSearch: View {
    let onPick: (LyricSong) -> Void
    @State private var query = ""
    @State private var songs: [LyricSong] = []
    @State private var isLoading = true
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PickerLabel(text: "Which song?")
            TextField("Search songs or artists", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(Color.Theme.textPrimary)
                .padding(8)
                .background(Color.Theme.bgCard)
                .cornerRadius(8)

            if failed {
                muted("Couldn't load songs.")
            } else if isLoading && songs.isEmpty {
                ProgressView().tint(Color.Theme.textSecondary)
            } else if songs.isEmpty {
                muted(query.isEmpty ? "No songs have lyrics yet. Artists add them on the web, in Your Music." : "No songs match.")
            } else {
                ForEach(songs) { song in
                    Button { onPick(song) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(song.title)
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.Theme.textBright)
                            Text(song.artistName ?? "")
                                .font(.caption)
                                .foregroundStyle(Color.Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        // Re-runs as the query changes; the pause stops a request per keystroke.
        .task(id: query) {
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            isLoading = true
            do {
                songs = try await LyricsAPI.songs(matching: query)
                failed = false
            } catch is CancellationError {
                return
            } catch {
                failed = true
            }
            isLoading = false
        }
    }

    private func muted(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Color.Theme.textSecondary)
    }
}

private struct LinePicker: View {
    let song: LyricSong
    @Bindable var viewModel: FeedViewModel
    @State private var lyrics = LyricsViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(song.title).font(.subheadline.bold()).foregroundStyle(Color.Theme.textBright)
                Text("· \(song.artistName ?? "")").font(.caption).foregroundStyle(Color.Theme.textSecondary)
                Spacer()
                Button("Change song") { viewModel.clearBarsPick() }
                    .font(.caption)
                    .foregroundStyle(Color.Theme.accentLight)
            }
            PickerLabel(text: "Which line?")

            if let page = lyrics.page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(page.lines.enumerated()), id: \.offset) { index, line in
                            if Bars.isAnnotatable(line) {
                                let selected = viewModel.barsLineIndex == index
                                Button {
                                    viewModel.barsLineIndex = index
                                    viewModel.barsLineText = line
                                } label: {
                                    Text(line)
                                        .font(.subheadline)
                                        .fontWeight(selected ? .semibold : .regular)
                                        .foregroundStyle(selected ? Color.Theme.textBright : Color.Theme.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 5)
                                        .padding(.horizontal, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(selected ? Color.Theme.accent.opacity(0.2) : Color.clear)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6)
                                                .stroke(selected ? Color.Theme.accent : Color.clear, lineWidth: 1)
                                        )
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            } else {
                                Spacer().frame(height: 8)
                            }
                        }
                    }
                }
                .frame(maxHeight: 240)
            } else if lyrics.errorMessage != nil {
                Text("Couldn't load the lyrics.").font(.footnote).foregroundStyle(Color.Theme.textSecondary)
            } else {
                ProgressView().tint(Color.Theme.textSecondary)
            }
        }
        .task {
            await lyrics.load(trackId: song.trackId)
            // Lyrics taken down since the search: back to choosing a song.
            if let page = lyrics.page, page.lines.isEmpty { viewModel.clearBarsPick() }
        }
    }
}
