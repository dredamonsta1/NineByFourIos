import SwiftUI

/// Discover → People. Search other users by username; before you type, people
/// with similar taste. Tap someone to open their profile.
struct PeopleSearchView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var viewModel = PeopleSearchViewModel()
    @State private var openProfileId: Int?
    @FocusState private var searchFocused: Bool

    var body: some View {
        if authManager.isAuthenticated {
            content
        } else {
            VStack(spacing: 10) {
                Image(systemName: "person.2")
                    .font(.largeTitle)
                    .foregroundStyle(Color.Theme.textSecondary)
                Text("Sign in to find people")
                    .font(.headline)
                    .foregroundStyle(Color.Theme.textPrimary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            searchField
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if viewModel.isQueryLongEnough {
                        searchResults
                    } else {
                        suggestionsList
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .task {
            await viewModel.loadStart(myUserId: authManager.currentUser?.id)
        }
        // Wait for a pause in typing; a new keystroke cancels the old search.
        .task(id: viewModel.trimmedQuery) {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await viewModel.search()
        }
        .sheet(item: Binding(
            get: { openProfileId.map { PersonSheetItem(userId: $0) } },
            set: { openProfileId = $0?.userId }
        )) { item in
            UserProfileView(userId: item.userId)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.Theme.textSecondary)
            TextField("Search people", text: $viewModel.query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .foregroundStyle(Color.Theme.textPrimary)
            if !viewModel.query.isEmpty {
                Button {
                    viewModel.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.Theme.textSecondary)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(10)
        .background(Color.Theme.bgCard)
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(searchFocused ? Color.Theme.accent : Color.Theme.borderDefault, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var searchResults: some View {
        if let error = viewModel.searchError {
            note(error, color: Color.Theme.error)
        } else if viewModel.searchedQuery == viewModel.trimmedQuery {
            if viewModel.results.isEmpty {
                note("No one found for \"\(viewModel.trimmedQuery)\".")
            } else {
                ForEach(viewModel.results) { user in
                    PersonRow(
                        username: user.username,
                        detail: nil,
                        isFollowing: followBinding(user.userId),
                        userId: user.userId,
                        onOpen: { openProfileId = user.userId }
                    )
                }
            }
        } else {
            ProgressView()
                .tint(Color.Theme.accent)
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
        }
    }

    @ViewBuilder
    private var suggestionsList: some View {
        if viewModel.suggestions.isEmpty {
            note("Type at least \(PeopleSearchViewModel.minQueryLength) letters of a username.")
        } else {
            Text("People with similar taste")
                .font(.headline)
                .foregroundStyle(Color.Theme.textPrimary)
                .padding(.top, 4)
            ForEach(viewModel.suggestions) { s in
                PersonRow(
                    username: s.username,
                    detail: "\(s.overlapCount) shared \(s.overlapCount == 1 ? "artist" : "artists")",
                    isFollowing: followBinding(s.userId),
                    userId: s.userId,
                    onOpen: { openProfileId = s.userId }
                )
            }
        }
    }

    private func followBinding(_ userId: Int) -> Binding<Bool> {
        Binding(
            get: { viewModel.isFollowing(userId) },
            set: { viewModel.setFollowing(userId, $0) }
        )
    }

    private func note(_ text: String, color: Color = Color.Theme.textSecondary) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            .padding(.top, 24)
    }
}

private struct PersonRow: View {
    let username: String
    let detail: String?
    @Binding var isFollowing: Bool
    let userId: Int
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    Image(systemName: "person.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.Theme.textSecondary)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(username)
                            .font(.subheadline.bold())
                            .foregroundStyle(Color.Theme.textPrimary)
                        if let detail {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(Color.Theme.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.Theme.accent.opacity(0.15))
                                .cornerRadius(20)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(username)'s profile")

            FollowButton(userId: userId, isFollowing: $isFollowing)
        }
        .padding(12)
        .background(Color.Theme.bgCard)
        .cornerRadius(10)
    }
}

private struct PersonSheetItem: Identifiable {
    let userId: Int
    var id: Int { userId }
}
