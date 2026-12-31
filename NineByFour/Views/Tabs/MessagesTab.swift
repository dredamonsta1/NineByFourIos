import SwiftUI

struct MessagesTab: View {
    enum Section: String, CaseIterable, Identifiable {
        case direct = "Direct"
        case groups = "Groups"
        var id: String { rawValue }
    }

    @Environment(AuthManager.self) private var authManager
    @Environment(Router.self) private var router
    @Bindable var viewModel: MessagesViewModel
    @State private var section: Section = .direct
    @State private var path = NavigationPath()
    @State private var showNewGroup = false

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Color.Theme.bgBase.ignoresSafeArea()

                if !authManager.isAuthenticated {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color.Theme.textSecondary)
                        Text("Login to view messages")
                            .foregroundStyle(Color.Theme.textSecondary)
                    }
                } else {
                    VStack(spacing: 0) {
                        Picker("Messages", selection: $section) {
                            ForEach(Section.allCases) { s in
                                Text(label(for: s)).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)

                        switch section {
                        case .direct: direct
                        case .groups: groups
                        }
                    }
                }
            }
            .navigationTitle("Messages")
            .brandedNavBar()
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                if authManager.isAuthenticated && section == .groups {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button { showNewGroup = true } label: { Image(systemName: "square.and.pencil") }
                            .accessibilityLabel("New group")
                    }
                }
            }
            .navigationDestination(for: Conversation.self) { ChatView(conversation: $0) }
            .navigationDestination(for: GroupRoute.self) { route in
                GroupChatView(
                    route: route,
                    onLeft: {
                        path = NavigationPath()
                        Task { await viewModel.loadGroups() }
                    },
                    onRead: { Task { await viewModel.loadGroups() } }
                )
            }
            .sheet(isPresented: $showNewGroup) {
                NewGroupView { g in
                    Task { await viewModel.loadGroups() }
                    path.append(GroupRoute(id: g.id, name: g.name))
                }
            }
        }
        .task(id: authManager.isAuthenticated) {
            guard authManager.isAuthenticated else {
                viewModel.stopPolling()
                viewModel.reset()
                return
            }
            await viewModel.loadConversations()
            await viewModel.loadUnreadCount()
            await viewModel.loadGroups()
            viewModel.startPolling()
        }
        // A tapped group-message push: show that group (also on a cold start).
        .onChange(of: router.pendingGroupId, initial: true) { _, id in
            guard let id, authManager.isAuthenticated else { return }
            router.pendingGroupId = nil
            section = .groups
            let name = viewModel.groups.first { $0.id == id }?.name ?? "Group"
            path = NavigationPath()
            path.append(GroupRoute(id: id, name: name))
        }
    }

    private func label(for s: Section) -> String {
        let n = s == .direct ? viewModel.unreadCount : viewModel.groupUnreadCount
        return n > 0 ? "\(s.rawValue) (\(n))" : s.rawValue
    }

    @ViewBuilder private var direct: some View {
        if viewModel.isLoading && viewModel.conversations.isEmpty {
            LoadingStateView()
        } else if let error = viewModel.errorMessage, viewModel.conversations.isEmpty {
            ErrorStateView(message: error) {
                Task { await viewModel.loadConversations() }
            }
        } else if viewModel.conversations.isEmpty {
            empty("envelope.open", "No conversations yet")
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(viewModel.conversations) { conversation in
                        NavigationLink(value: conversation) {
                            ConversationRow(conversation: conversation)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .refreshable { await viewModel.loadConversations() }
        }
    }

    @ViewBuilder private var groups: some View {
        if !viewModel.groupsLoaded {
            LoadingStateView()
        } else if let error = viewModel.groupsError, viewModel.groups.isEmpty {
            ErrorStateView(message: error) { Task { await viewModel.loadGroups() } }
        } else if viewModel.groups.isEmpty {
            VStack(spacing: 14) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.Theme.textSecondary)
                Text("No groups yet. Start one with people you follow who follow you back.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.Theme.textSecondary)
                    .padding(.horizontal, 32)
                Button("New group") { showNewGroup = true }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.Theme.accent)
            }
            .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(viewModel.groups) { g in
                        NavigationLink(value: GroupRoute(id: g.id, name: g.name)) {
                            GroupRow(group: g)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .refreshable { await viewModel.loadGroups() }
        }
    }

    private func empty(_ icon: String, _ text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundStyle(Color.Theme.textSecondary)
            Text(text).foregroundStyle(Color.Theme.textSecondary)
        }
        .frame(maxHeight: .infinity)
    }
}
