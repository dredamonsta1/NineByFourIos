import Foundation
import Observation

@Observable
final class MessagesViewModel {
    var conversations: [Conversation] = []
    var unreadCount: Int = 0
    // Group chats (nineByFourApi #216)
    var groups: [ChatGroup] = []
    var groupsLoaded = false
    var groupsError: String?

    /// Unread group messages, from the list.
    var groupUnreadCount: Int { groups.reduce(0) { $0 + $1.unreadCount } }
    /// The Messages tab badge: direct and group messages together.
    var totalUnreadCount: Int { unreadCount + groupUnreadCount }
    var isLoading = false
    var errorMessage: String?

    private var pollingTask: Task<Void, Never>?

    @MainActor
    func loadConversations() async {
        isLoading = conversations.isEmpty
        errorMessage = nil

        do {
            conversations = try await APIClient.shared.request(endpoint: .conversations)
        } catch let error as APIError {
            if conversations.isEmpty {
                errorMessage = error.errorDescription
            }
        } catch {
            if conversations.isEmpty {
                errorMessage = "Failed to load conversations."
            }
        }

        isLoading = false
    }

    @MainActor
    func loadUnreadCount() async {
        do {
            let response: UnreadCountResponse = try await APIClient.shared.request(endpoint: .unreadCount)
            unreadCount = response.count
        } catch {
            // Silently fail on badge count
        }
    }

    @MainActor
    func loadGroups() async {
        do {
            let r: GroupsResponse = try await APIClient.shared.request(endpoint: .groups)
            groups = r.groups
            groupsError = nil
        } catch {
            if groups.isEmpty { groupsError = "Couldn't load your groups." }
        }
        groupsLoaded = true
    }

    /// Signed out: nothing to show.
    @MainActor
    func reset() {
        conversations = []
        unreadCount = 0
        groups = []
        groupsLoaded = false
    }

    func startPolling() {
        stopPolling()
        pollingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled else { break }
                await self.loadUnreadCount()

                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { break }
                await self.loadConversations()
                await self.loadGroups()
            }
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }
}
