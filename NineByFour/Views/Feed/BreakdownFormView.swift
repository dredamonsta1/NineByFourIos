import SwiftUI

/// Break down a bar (Story 50): pick a song, the line, then say what it means.
/// On a song whose artist added lyrics the fan taps the line; on any other
/// song they type it (2 lines, 150 characters: a quote, never the lyrics).
///
/// - `song`: a fixed song (the lyrics page); otherwise the fan picks one.
/// - `promptId`: a fixed Bar of the week to enter (the prompt page).
/// - `offerPrompt`: offer the open Bar of the week as a toggle (the composer).
struct BreakdownFormView: View {
    var song: LyricSong?
    var promptId: Int?
    var offerPrompt = false
    let onPosted: () -> Void

    @State private var picked: LyricSong?
    @State private var lineIndex: Int?
    @State private var quote = ""
    @State private var note = ""
    @State private var openPrompt: BarPrompt?
    @State private var enterPrompt = true
    @State private var saving = false
    @State private var error: String?

    private var current: LyricSong? { song ?? picked }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let current {
                form(for: current)
            } else {
                ArtistSongPicker { picked = $0 }
            }
        }
        .padding(12)
        .background(Color.Theme.bgInput)
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.Theme.borderDefault, lineWidth: 1))
        .task {
            guard offerPrompt, promptId == nil else { return }
            openPrompt = (try? await LyricsAPI.prompts())?.first { $0.isOpen() }
        }
    }

    @ViewBuilder
    private func form(for song: LyricSong) -> some View {
        if self.song == nil {
            HStack(alignment: .firstTextBaseline) {
                Text(song.title).font(.subheadline.bold()).foregroundStyle(Color.Theme.textBright)
                Text("· \(song.artistName ?? "")").font(.caption).foregroundStyle(Color.Theme.textSecondary)
                Spacer()
                Button("Change song") { reset() }
                    .font(.caption)
                    .foregroundStyle(Color.Theme.accentLight)
            }
        }

        if song.tapsLine {
            LinePickerList(song: song, lineIndex: $lineIndex) {
                // Lyrics taken down since the search: the fan types the line instead.
                picked = LyricSong(trackId: song.trackId, title: song.title, albumName: song.albumName,
                                   artistId: song.artistId, artistName: song.artistName, hasLyrics: false)
            }
        } else {
            FieldLabel(text: "The line")
            TextField("Type the bar you're breaking down", text: $quote, axis: .vertical)
                .lineLimit(2...3)
                .foregroundStyle(Color.Theme.textPrimary)
                .padding(8)
                .background(Color.Theme.bgCard)
                .cornerRadius(8)
                .accessibilityLabel("The line")
            Text(quoteProblem ?? "Up to 2 lines, \(Bars.maxQuoteLength) characters. Quote the bar, not the verse.")
                .font(.caption)
                .foregroundStyle(quoteProblem == nil ? Color.Theme.textSecondary : Color.Theme.error)
        }

        FieldLabel(text: "What does it mean?")
        TextField("The reference, the double meaning, why it hits", text: $note, axis: .vertical)
            .lineLimit(3...6)
            .foregroundStyle(Color.Theme.textPrimary)
            .padding(8)
            .background(Color.Theme.bgCard)
            .cornerRadius(8)
            .accessibilityLabel("What does it mean?")

        if let openPrompt {
            Toggle(isOn: $enterPrompt) {
                Text("Enter Bar of the week: “\(openPrompt.title)”")
                    .font(.footnote)
                    .foregroundStyle(Color.Theme.textPrimary)
            }
            .tint(Color.Theme.accent)
        }

        if let error {
            Text(error).font(.caption).foregroundStyle(Color.Theme.error)
        }

        Button {
            Task { await submit(song) }
        } label: {
            Text(saving ? "Posting…" : "Post breakdown")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .padding(12)
                .background(Color.Theme.contrast)
                .foregroundStyle(Color.Theme.bgBase)
                .cornerRadius(8)
        }
        .disabled(!ready(song))
        .opacity(ready(song) ? 1 : 0.5)

        Text("It also goes to the feed as a #bars post.")
            .font(.caption2)
            .foregroundStyle(Color.Theme.textSecondary)
    }

    private var quoteProblem: String? {
        quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Bars.quoteProblem(quote)
    }

    private func ready(_ song: LyricSong) -> Bool {
        let noteText = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let lineOK = song.tapsLine ? lineIndex != nil : Bars.quoteProblem(quote) == nil
        return lineOK && !noteText.isEmpty && noteText.count <= Bars.maxNoteLength && !saving
    }

    private func reset() {
        picked = nil
        lineIndex = nil
        quote = ""
        error = nil
    }

    @MainActor
    private func submit(_ song: LyricSong) async {
        guard ready(song) else { return }
        saving = true
        error = nil
        defer { saving = false }
        let body = BreakdownBody(
            lineIndex: song.tapsLine ? lineIndex : nil,
            lineText: song.tapsLine ? nil : quote,
            body: note.trimmingCharacters(in: .whitespacesAndNewlines),
            promptId: promptId ?? (enterPrompt ? openPrompt?.id : nil)
        )
        do {
            try await LyricsAPI.postBreakdown(trackId: song.trackId, body: body)
            note = ""
            quote = ""
            lineIndex = nil
            if self.song == nil { picked = nil }
            onPosted()
        } catch let APIError.forbidden(message?) where !message.isEmpty {
            error = message
        } catch let e as APIError {
            error = e.errorDescription ?? "Couldn't post your breakdown."
        } catch {
            self.error = "Couldn't post your breakdown."
        }
    }
}

private struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption.bold())
            .textCase(.uppercase)
            .foregroundStyle(Color.Theme.textSecondary)
    }
}

/// Artist first, then their song: there's no title search across every song.
private struct ArtistSongPicker: View {
    let onPick: (LyricSong) -> Void
    @State private var artistQuery = ""
    @State private var artists: [Artist] = []
    @State private var artist: Artist?
    @State private var songQuery = ""
    @State private var songs: [LyricSong] = []
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let artist {
                HStack {
                    Text(artist.artistName).font(.subheadline.bold()).foregroundStyle(Color.Theme.textBright)
                    Spacer()
                    Button("Change artist") {
                        self.artist = nil
                        songQuery = ""
                        songs = []
                    }
                    .font(.caption)
                    .foregroundStyle(Color.Theme.accentLight)
                }
                FieldLabel(text: "Which song?")
                searchField("Filter by title", text: $songQuery)
                if failed {
                    muted("Couldn't load songs.")
                } else if loading && songs.isEmpty {
                    ProgressView().tint(Color.Theme.textSecondary)
                } else if songs.isEmpty {
                    muted(songQuery.isEmpty ? "We don't have songs for this artist yet." : "No songs match.")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(songs) { song in
                                row(title: song.title,
                                    subtitle: [song.albumName, song.hasLyrics == true ? "lyrics" : nil].compactMap { $0 }.joined(separator: " · ")) {
                                    onPick(song)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 260)
                }
            } else {
                FieldLabel(text: "Whose song?")
                searchField("Search an artist", text: $artistQuery)
                if artistQuery.trimmingCharacters(in: .whitespaces).count >= 2 {
                    if failed {
                        muted("Couldn't search artists.")
                    } else if loading && artists.isEmpty {
                        ProgressView().tint(Color.Theme.textSecondary)
                    } else if artists.isEmpty {
                        muted("No artists match.")
                    } else {
                        ForEach(artists) { a in
                            row(title: a.artistName, subtitle: nil) { artist = a }
                        }
                    }
                }
            }
        }
        // Re-run as the query changes; the pause stops a request per keystroke.
        .task(id: artistQuery) {
            guard artist == nil else { return }
            let q = artistQuery.trimmingCharacters(in: .whitespaces)
            guard q.count >= 2 else { artists = []; return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            loading = true
            defer { loading = false }
            do {
                artists = try await LyricsAPI.artists(matching: q)
                failed = false
            } catch is CancellationError {
            } catch {
                failed = true
            }
        }
        .task(id: "\(artist?.artistId ?? 0)|\(songQuery)") {
            guard let artist else { return }
            if !songQuery.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            loading = true
            defer { loading = false }
            do {
                songs = try await LyricsAPI.songs(artistId: artist.artistId, matching: songQuery)
                failed = false
            } catch is CancellationError {
            } catch {
                failed = true
            }
        }
    }

    private func searchField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .foregroundStyle(Color.Theme.textPrimary)
            .padding(8)
            .background(Color.Theme.bgCard)
            .cornerRadius(8)
    }

    private func row(title: String, subtitle: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.bold()).foregroundStyle(Color.Theme.textBright)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(Color.Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func muted(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Color.Theme.textSecondary)
    }
}

/// The lyrics of a song with artist lyrics, one tappable line each.
private struct LinePickerList: View {
    let song: LyricSong
    @Binding var lineIndex: Int?
    let onNoLyrics: () -> Void
    @State private var lyrics = LyricsViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Which line?")
            if let page = lyrics.page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(page.lines.enumerated()), id: \.offset) { index, line in
                            if Bars.isAnnotatable(line) {
                                let selected = lineIndex == index
                                Button { lineIndex = index } label: {
                                    Text(line)
                                        .font(.subheadline)
                                        .fontWeight(selected ? .semibold : .regular)
                                        .foregroundStyle(selected ? Color.Theme.textBright : Color.Theme.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 5)
                                        .padding(.horizontal, 8)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.Theme.accent.opacity(0.2) : Color.clear))
                                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Color.Theme.accent : Color.clear, lineWidth: 1))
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
            if let page = lyrics.page, page.lines.isEmpty { onNoLyrics() }
        }
    }
}
