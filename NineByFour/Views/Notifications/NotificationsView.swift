import SwiftUI

/// The bell in the Feed tab's top bar, with the unread count on it.
struct NotificationBell: View {
    let badge: String?

    var body: some View {
        Image(systemName: "bell.fill")
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.Theme.textBright)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(Color.Theme.hot))
                        .offset(x: 9, y: -8)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(badge.map { "Notifications, \($0) unread" } ?? "Notifications")
    }
}

/// Your notifications, newest first. Opening it marks them read.
struct NotificationsView: View {
    @Bindable var viewModel: NotificationsViewModel
    @Environment(Router.self) private var router
    @State private var profileUserId: Int?
    @State private var promptRoute: PromptRoute?

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()
            if viewModel.isLoading {
                LoadingStateView()
            } else if let error = viewModel.errorMessage {
                ErrorStateView(message: error) { Task { await viewModel.load() } }
            } else if viewModel.items.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "bell")
                        .font(.system(size: 36))
                        .foregroundStyle(Color.Theme.textSecondary)
                    Text("Nothing yet. New followers, comments on your posts and Bar of the week wins show up here.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .padding(.horizontal, 32)
                }
            } else {
                List {
                    ForEach(viewModel.items) { n in
                        Button { open(n) } label: { NotificationRow(notification: n) }
                            .listRowBackground(n.isUnread ? Color.Theme.accent.opacity(0.12) : Color.Theme.bgBase)
                            .listRowSeparatorTint(Color.Theme.borderDefault)
                    }
                    if viewModel.nextBefore != nil {
                        Button {
                            Task { await viewModel.loadMore() }
                        } label: {
                            Text(viewModel.isLoadingMore ? "Loading…" : "Show older")
                                .frame(maxWidth: .infinity)
                                .foregroundStyle(Color.Theme.accent)
                        }
                        .disabled(viewModel.isLoadingMore)
                        .listRowBackground(Color.Theme.bgBase)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .refreshable { await viewModel.load() }
            }
        }
        // Push is off in Settings: say so, with a way there.
        .safeAreaInset(edge: .top) {
            if PushManager.shared.permission == .denied {
                PushOffRow()
            }
        }
        // The first visit asks for push permission (the prompt has context here).
        .task { await PushManager.shared.askIfNeeded() }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationDestination(item: $promptRoute) { PromptView(promptId: $0.id) }
        .sheet(item: Binding(
            get: { profileUserId.map { NotificationProfileItem(userId: $0) } },
            set: { profileUserId = $0?.userId }
        )) { UserProfileView(userId: $0.userId) }
        .task { await viewModel.load() }
    }

    private func open(_ n: AppNotification) {
        switch n.destination {
        case .profile(let userId): profileUserId = userId
        case .myProfile: router.selectedTab = .profile
        case .prompt(let id): promptRoute = PromptRoute(id: id)
        case .none: break
        }
    }
}

private struct NotificationProfileItem: Identifiable {
    let userId: Int
    var id: Int { userId }
}

private struct NotificationRow: View {
    let notification: AppNotification

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if notification.kind == .barWin {
                Text("🎤")
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.Theme.bgCardElevated))
            } else {
                UserAvatar(imagePath: notification.actorImage, name: notification.actorUsername, size: 36)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(notification.text)
                    .font(.subheadline)
                    .foregroundStyle(Color.Theme.textBright)
                if let quote = notification.quote {
                    Text("“\(quote)”")
                        .font(.footnote)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .lineLimit(2)
                }
                Text(AppNotification.shortAgo(notification.createdAt))
                    .font(.caption)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
            Spacer(minLength: 0)
            if notification.isUnread {
                Circle().fill(Color.Theme.accent).frame(width: 8, height: 8).padding(.top, 6)
                    .accessibilityLabel("New")
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

/// Shown above the list when push notifications are turned off for StanBox.
private struct PushOffRow: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "bell.slash.fill")
                    .foregroundStyle(Color.Theme.textSecondary)
                Text("Push notifications are off. Turn them on in Settings to hear about follows and comments.")
                    .font(.footnote)
                    .foregroundStyle(Color.Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
            .padding(12)
            .background(Color.Theme.bgSurface)
        }
        .accessibilityHint("Opens Settings")
    }
}
