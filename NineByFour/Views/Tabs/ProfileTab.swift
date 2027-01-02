import SwiftUI

struct ProfileTab: View {
    @Environment(AuthManager.self) private var authManager
    @State private var viewModel = ProfileViewModel()
    @State private var showImagePicker = false
    @State private var showFollowers = false
    @State private var showDeleteAccount = false
    @State private var showBlockedUsers = false
    @AppStorage(ThemeChoice.storageKey) private var themeChoice = ThemeChoice.system.rawValue
    @State private var showFollowing = false
    @State private var searchDebounce: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.Theme.bgBase.ignoresSafeArea()

                if !authManager.isAuthenticated {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color.Theme.textSecondary)
                        Text("Login to view your profile")
                            .foregroundStyle(Color.Theme.textSecondary)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 20) {
                            // Profile header
                            VStack(spacing: 12) {
                                Button {
                                    showImagePicker = true
                                } label: {
                                    if let imageUrl = authManager.currentUser?.profileImage, !imageUrl.isEmpty {
                                        CachedAsyncImage(url: imageUrl.fullImageURL, cornerRadius: 45)
                                            .frame(width: 90, height: 90)
                                    } else {
                                        Image(systemName: "person.circle.fill")
                                            .font(.system(size: 80))
                                            .foregroundStyle(Color.Theme.textSecondary)
                                    }
                                }

                                Text(authManager.currentUser?.username ?? "")
                                    .font(.title2.bold())
                                    .foregroundStyle(Color.Theme.textBright)

                                if let myId = authManager.currentUser?.id {
                                    TriviaStreakPill(userId: myId)
                                }

                                if let email = authManager.currentUser?.email, !email.isEmpty {
                                    Text(email)
                                        .font(.caption)
                                        .foregroundStyle(Color.Theme.textSecondary)
                                }
                            }
                            .padding(.top, 8)

                            // Stats row
                            HStack(spacing: 32) {
                                Button {
                                    showFollowers = true
                                } label: {
                                    VStack(spacing: 4) {
                                        Text("\(viewModel.followers.count)")
                                            .font(.headline)
                                            .foregroundStyle(Color.Theme.textBright)
                                        Text("Followers")
                                            .font(.caption)
                                            .foregroundStyle(Color.Theme.textSecondary)
                                    }
                                }

                                Button {
                                    showFollowing = true
                                } label: {
                                    VStack(spacing: 4) {
                                        Text("\(viewModel.following.count)")
                                            .font(.headline)
                                            .foregroundStyle(Color.Theme.textBright)
                                        Text("Following")
                                            .font(.caption)
                                            .foregroundStyle(Color.Theme.textSecondary)
                                    }
                                }
                            }
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(Color.Theme.bgCard)
                            .cornerRadius(12)

                            // My List section
                            VStack(alignment: .leading, spacing: 10) {
                                Text("My List")
                                    .font(.headline)
                                    .foregroundStyle(Color.Theme.textPrimary)

                                // The payoff for building a Top 20. Sits above
                                // the search so a new user sees what the list is
                                // FOR before being asked to fill it.
                                MusicPersonalityCard(
                                    artists: viewModel.profileList,
                                    title: authManager.currentUser?.musicPersonalityTitle,
                                    description: authManager.currentUser?.musicPersonalityDesc,
                                    isPublic: authManager.currentUser?.musicPersonalityPublic ?? false,
                                    onGenerated: { title, desc in
                                        authManager.currentUser?.musicPersonalityTitle = title
                                        authManager.currentUser?.musicPersonalityDesc = desc
                                    },
                                    onVisibilityChanged: { isPublic in
                                        authManager.currentUser?.musicPersonalityPublic = isPublic
                                        Task {
                                            try? await APIClient.shared.requestVoid(
                                                endpoint: .musicPersonalityVisibility,
                                                body: ["public": isPublic]
                                            )
                                        }
                                    }
                                )

                                // Artist search
                                VStack(spacing: 6) {
                                    SearchBar(text: $viewModel.searchText, placeholder: "Search for an artist...")
                                        .onChange(of: viewModel.searchText) { _, _ in
                                            searchDebounce?.cancel()
                                            searchDebounce = Task {
                                                try? await Task.sleep(for: .milliseconds(400))
                                                guard !Task.isCancelled else { return }
                                                await viewModel.searchArtists()
                                            }
                                        }

                                    Text("\(viewModel.profileList.count)/20 artists in your list")
                                        .font(.caption)
                                        .foregroundStyle(Color.Theme.textSecondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }

                                // Show search results when searching, otherwise show saved list
                                if viewModel.searchLoading {
                                    ProgressView()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                } else if !viewModel.searchText.isEmpty {
                                    if viewModel.searchResults.isEmpty {
                                        Text("No artists found")
                                            .font(.subheadline)
                                            .foregroundStyle(Color.Theme.textSecondary)
                                            .frame(maxWidth: .infinity, alignment: .center)
                                            .padding(.vertical, 8)
                                    } else {
                                        LazyVStack(spacing: 8) {
                                            ForEach(viewModel.searchResults) { artist in
                                                ArtistSearchRow(
                                                    artist: artist,
                                                    isAdded: viewModel.profileListIds.contains(artist.artistId),
                                                    isListFull: viewModel.isListFull
                                                ) {
                                                    Task { await viewModel.addToProfileList(artist: artist) }
                                                }
                                            }
                                        }
                                    }
                                } else if viewModel.profileList.isEmpty {
                                    Text("No artists in your list yet")
                                        .font(.subheadline)
                                        .foregroundStyle(Color.Theme.textSecondary)
                                        .frame(maxWidth: .infinity, alignment: .center)
                                        .padding(.vertical, 20)
                                } else {
                                    // The Top 20 as an identity artifact, not
                                    // a browse list. #1 gets real estate, and
                                    // tier/tenure are first-class.
                                    Top20Shrine(
                                        entries: viewModel.shrineEntries,
                                        onRemove: { artistId in
                                            Task {
                                                await viewModel.removeFromProfileList(artistId: artistId)
                                            }
                                        }
                                    )
                                }
                            }

                            // Story 48 round 2: your invite link.
                            InvitesSection()
                                .padding(.horizontal, 16)

                            // Ported from web: both were invisible on the
                            // phone that shares them.
                            QuarterlyPicksSection(response: viewModel.quarterlyPicks)
                            CratesSection(crates: viewModel.crates)

                            // Similar taste suggestions
                            if !viewModel.tasteSuggestions.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("People with similar taste")
                                        .font(.headline)
                                        .foregroundStyle(Color.Theme.textPrimary)

                                    LazyVStack(spacing: 8) {
                                        ForEach(viewModel.tasteSuggestions) { suggestion in
                                            SuggestionRow(suggestion: suggestion)
                                        }
                                    }
                                }
                            }

                            // Logout button
                            // Story 68: System follows the phone; Light / Dark override it.
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Appearance")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.Theme.textSecondary)
                                Picker("Appearance", selection: $themeChoice) {
                                    ForEach(ThemeChoice.allCases) { choice in
                                        Text(choice.label).tag(choice.rawValue)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }
                            .padding(.top, 8)

                            Button {
                                authManager.logout()
                            } label: {
                                HStack {
                                    Image(systemName: "rectangle.portrait.and.arrow.right")
                                    Text("Logout")
                                }
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(14)
                                .background(Color.Theme.error.opacity(0.15))
                                .foregroundStyle(Color.Theme.error)
                                .cornerRadius(8)
                            }
                            .padding(.top, 8)

                            // Unblocking has to live somewhere. Blocking
                            // without a way back is a trap: it is reached for
                            // in a bad moment and is otherwise permanent.
                            Button {
                                showBlockedUsers = true
                            } label: {
                                Text("Blocked accounts")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.Theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .padding(.top, 8)

                            Button {
                                showDeleteAccount = true
                            } label: {
                                Text("Delete account")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.Theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .padding(.top, 4)

                            AboutLinks()
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                    .refreshable {
                        await loadProfileData()
                    }
                }
            }
            .navigationTitle("Profile")
            .brandedNavBar()
            .sheet(isPresented: $showBlockedUsers) {
                BlockedUsersView()
            }
            .sheet(isPresented: $showDeleteAccount) {
                DeleteAccountView(username: authManager.currentUser?.username ?? "")
            }
            .sheet(isPresented: $showImagePicker) {
                ImagePickerView { newImageUrl in
                    authManager.currentUser?.profileImage = newImageUrl
                }
            }
            .sheet(isPresented: $showFollowers) {
                followListSheet(title: "Followers", users: viewModel.followers)
            }
            .sheet(isPresented: $showFollowing) {
                followListSheet(title: "Following", users: viewModel.following)
            }
        }
        .task {
            if authManager.isAuthenticated {
                await loadProfileData()
            }
        }
    }

    private func loadProfileData() async {
        await viewModel.loadProfileList()
        if let userId = authManager.currentUser?.id {
            async let f: () = viewModel.loadFollowers(userId: userId)
            async let g: () = viewModel.loadFollowing(userId: userId)
            async let s: () = viewModel.loadTasteSuggestions()
            async let r: () = viewModel.loadStanRanks(userId: userId)
            async let c: () = viewModel.loadCrates()
            async let q: () = viewModel.loadQuarterlyPicks()
            _ = await (f, g, s, r, c, q)
        }
    }

    private func followListSheet(title: String, users: [FollowUser]) -> some View {
        FollowListSheet(title: title, users: users, currentUserId: authManager.currentUser?.id)
    }
}

private struct FollowListSheet: View {
    let title: String
    let users: [FollowUser]
    let currentUserId: Int?
    @State private var activeConversation: Conversation?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.Theme.bgBase.ignoresSafeArea()

                if users.isEmpty {
                    Text("No \(title.lowercased()) yet")
                        .foregroundStyle(Color.Theme.textSecondary)
                } else {
                    List(users) { user in
                        HStack(spacing: 12) {
                            Image(systemName: "person.circle.fill")
                                .font(.title2)
                                .foregroundStyle(Color.Theme.textSecondary)

                            Text(user.username)
                                .foregroundStyle(Color.Theme.textPrimary)

                            Spacer()

                            DMButton(targetUserId: user.userId, targetUsername: user.username) { conversation in
                                activeConversation = conversation
                            }
                        }
                        .listRowBackground(Color.Theme.bgCard)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $activeConversation) { conversation in
                ChatView(conversation: conversation)
            }
        }
    }
}

private struct DMButton: View {
    let targetUserId: Int
    let targetUsername: String
    let onOpenChat: (Conversation) -> Void

    @State private var canDM = false
    @State private var existingConvId: Int?
    @State private var isLoading = true

    var body: some View {
        if isLoading {
            ProgressView()
                .scaleEffect(0.7)
                .task { await checkDM() }
        } else if canDM {
            Button {
                Task { await openConversation() }
            } label: {
                Image(systemName: "envelope.fill")
                    .font(.caption)
                    .foregroundStyle(Color.Theme.accent)
                    .padding(8)
                    .background(Color.Theme.accent.opacity(0.15))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
        }
    }

    private func checkDM() async {
        do {
            let response: CheckDMResponse = try await APIClient.shared.request(
                endpoint: .checkDM(userId: targetUserId)
            )
            canDM = response.canDM
            existingConvId = response.conversationId
        } catch {
            canDM = false
        }
        isLoading = false
    }

    private func openConversation() async {
        var convId = existingConvId

        if convId == nil {
            do {
                let response: CreateConversationResponse = try await APIClient.shared.request(
                    endpoint: .createConversation,
                    body: CreateConversationBody(recipientId: targetUserId)
                )
                convId = response.conversationId
            } catch {
                return
            }
        }

        guard let convId else { return }

        let conversation = Conversation(
            conversationId: convId,
            userOne: 0,
            userTwo: 0,
            otherUsername: targetUsername,
            otherUserId: targetUserId
        )
        onOpenChat(conversation)
    }
}

private struct SuggestionRow: View {
    let suggestion: TasteSuggestion
    @State private var isFollowing = false
    @State private var activeConversation: Conversation?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(suggestion.username)
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.Theme.textPrimary)
                Text("\(suggestion.overlapCount) shared \(suggestion.overlapCount == 1 ? "artist" : "artists")")
                    .font(.caption)
                    .foregroundStyle(Color.Theme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.Theme.accent.opacity(0.15))
                    .cornerRadius(20)
            }

            Spacer()

            FollowButton(userId: suggestion.userId, isFollowing: $isFollowing)

            DMButton(targetUserId: suggestion.userId, targetUsername: suggestion.username) { conversation in
                activeConversation = conversation
            }
        }
        .padding(12)
        .background(Color.Theme.bgCard)
        .cornerRadius(10)
        .navigationDestination(item: $activeConversation) { conversation in
            ChatView(conversation: conversation)
        }
    }
}

private struct CreateConversationBody: Encodable {
    let recipientId: Int

    enum CodingKeys: String, CodingKey {
        case recipientId = "recipient_id"
    }
}

private struct CreateConversationResponse: Codable {
    let conversationId: Int

    enum CodingKeys: String, CodingKey {
        case conversationId = "conversation_id"
    }
}
