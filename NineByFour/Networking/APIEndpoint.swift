import Foundation

nonisolated enum HTTPMethod: String, Sendable {
    case GET, POST, PUT, PATCH, DELETE
}

// Endpoint surface for the v1 fan iOS app. Artist-side commerce (uploads,
// pricing, Stripe Connect, YourMusic) and admin tooling stay on the web —
// see project_ios_v1_fan_app.md. The OTP pair (.requestCode/.verifyCode)
// is the iOS sign-in and sign-up path — verify-code creates the account when
// a username + invite code ride along, so there is no separate register call.
nonisolated enum APIEndpoint: Sendable {
    // MARK: - Auth
    case requestCode
    case verifyCode
    case me
    case userProfile(userId: Int)
    case uploadProfileImage
    case deleteAccount
    case mePurchases

    // MARK: - Artists (read-only on iOS — artist-side management is web)
    case artists
    case artist(id: Int)
    /// The newest artists, for the Recently added strip (Story 13).
    case recentArtists
    /// Artists in the same Top 20s as this one ("Fans also love").
    case relatedArtists(id: Int)
    /// Artists with a similar sound: shared genre tags plus co-listing (Story 29).
    case similarArtists(id: Int)

    // MARK: - Albums (Pillar B commerce)
    case albumStream(id: Int)
    /// An album's tracks (public metadata, no audio links).
    case albumTracks(id: Int)
    /// A signed, purchase-gated stream link for one track.
    case trackStream(id: Int)
    case albumPreview(id: Int)
    /// Landing/feed new releases (Story 49): drops first, then catalog.
    case newReleases
    /// Apple Music's 30s clip for an album (GET /artists/:id/preview?album=&provider=apple).
    case artistSample(artistId: Int)
    /// Live rooms (GET /rooms) and joining one (POST /rooms/:id/token).
    case liveRooms
    case roomToken(roomId: Int)
    /// Hosting (Phase 2): create, promote/demote a speaker, end.
    case createRoom
    case promoteInRoom(roomId: Int, userId: Int)
    case demoteInRoom(roomId: Int, userId: Int)
    case endRoom(roomId: Int)

    // MARK: - Live recordings (Internet Archive bootlegs)
    case liveRecordings(artistId: Int)
    case liveRecordingTracks(recordingId: Int)

    // MARK: - Feed
    case feed
    /// Bot posts (and, with include=album, album drops) for signed-out users.
    case publicFeed
    case feedText
    case feedImage
    case feedVideo
    case feedMusic
    case deleteFeedPost(type: String, id: Int)

    // MARK: - Lyric annotations (#bars, Story 50)
    /// Songs with lyrics, for the #bars picker (?q= searches).
    case lyricSongs
    case lyricsPage(trackId: Int)
    case annotateLine(trackId: Int)
    /// Newest annotations across all songs.
    case recentBars
    case voteAnnotation(id: Int)
    case unvoteAnnotation(id: Int)
    case deleteAnnotation(id: Int)
    /// Bar of the week prompts, and one prompt with its entries.
    case barPrompts
    case barPrompt(id: Int)

    // MARK: - Daily trivia
    case triviaToday
    case triviaAnswer
    case triviaStats(userId: Int)

    // Notifications (follows, comments on your posts, Bar of the week wins)
    case notifications
    case notificationsUnreadCount
    case markNotificationsRead
    // Push notifications: this phone's APNs token
    case registerPushDevice
    case removePushDevice(token: String)
    // Group chats
    case groups
    case groupsUnreadCount
    case createGroup
    case group(id: Int)
    case renameGroup(id: Int)
    case addGroupMembers(id: Int)
    case removeGroupMember(groupId: Int, userId: Int)
    case muteGroup(id: Int)
    case groupMessages(id: Int)
    case sendGroupMessage(id: Int)
    case markGroupRead(id: Int)
    // A verified artist's own track in a group (Story 67)
    case groupTrackSignature(id: Int)
    case shareGroupTrack(id: Int)
    case removeGroupTrack(id: Int)
    case groupTrackStream(groupId: Int, messageId: Int)

    // Timestamped song comments (the PlayerBar comment button)
    case createSongComment
    case songCommentsForPost(id: Int)
    case songCommentsForAlbum(id: Int)
    case songCommentsForTrack(id: Int)
    case songCommentsForLive(recordingId: Int)

    // MARK: - Moderation (App Store Guideline 1.2)
    case blockUser(userId: Int)
    case unblockUser(userId: Int)
    case blockedUsers
    case reportContent

    // MARK: - Music Personality
    case musicPersonality
    case musicPersonalityVisibility
    case stanCard(userId: Int)
    case myCrates
    case myQuarterlyPicks

    // MARK: - Image Posts
    case imagePosts
    case createImagePost
    case deleteImagePost(id: Int)

    // MARK: - Videos
    // Story 31: platform uploads. The YouTube endpoints these replaced
    // (/art/youtube-feed, /art/combined-video-feed, /art/music-videos) were
    // deleted on 2026-09-13 and returned 404.
    case videos

    // MARK: - Music
    case upcomingReleases

    // MARK: - Profile List (Top 20)
    case profileList
    case profileSuggestions
    case userProfileList(userId: Int)
    case addToProfileList(artistId: Int)
    case removeFromProfileList(artistId: Int)

    // MARK: - Follows (user → user)
    /// GET /users/search?q= (2+ characters; never includes you)
    case searchUsers
    case follow(userId: Int)
    case unfollow(userId: Int)
    case followers(userId: Int)
    case following(userId: Int)

    // MARK: - Messages
    case conversations
    case createConversation
    case conversationMessages(id: Int)
    case sendMessage(conversationId: Int)
    case markConversationRead(id: Int)
    case unreadCount
    case checkDM(userId: Int)

    // MARK: - Waitlist (sign-up flow only — admin entries surface is web)
    case waitlistJoin
    case waitlistVerify

    // MARK: - Events
    case events
    case createEvent
    case deleteEvent(id: Int)
    // Story 63: near me, one event, RSVPs
    case eventsNearby
    // Story 48
    case signupStatus
    case myInvites
    case invite(code: String)
    case usernameAvailable
    // Story 62b
    case artistEmotes(artistId: Int)
    case event(id: Int)
    case rsvpEvent(id: Int)
    case cancelRsvp(id: Int)
    case eventRsvps(id: Int)
    case decideRsvp(eventId: Int, userId: Int)

    var path: String {
        switch self {
        // Auth
        case .requestCode: return "/auth/send-code"
        case .verifyCode: return "/auth/verify-code"
        case .me: return "/users/me"
        case .userProfile(let userId): return "/users/\(userId)/profile"
        case .uploadProfileImage: return "/users/profile-image"
        case .deleteAccount: return "/users/me"
        case .mePurchases: return "/users/me/purchases"

        // Artists
        case .artists: return "/artists"
        case .artist(let id): return "/artists/\(id)"
        case .recentArtists: return "/artists/recent"
        case .relatedArtists(let id): return "/artists/\(id)/related"
        case .similarArtists(let id): return "/artists/\(id)/similar"

        // Albums
        case .albumStream(let id): return "/albums/\(id)/stream"
        case .albumTracks(let id): return "/albums/\(id)/tracks"
        case .trackStream(let id): return "/tracks/\(id)/stream"
        case .albumPreview(let id): return "/albums/\(id)/preview"
        case .newReleases: return "/albums/new-releases"
        case .artistSample(let artistId): return "/artists/\(artistId)/preview"
        case .liveRooms: return "/rooms"
        case .roomToken(let roomId): return "/rooms/\(roomId)/token"
        case .createRoom: return "/rooms"
        case .promoteInRoom(let roomId, let userId): return "/rooms/\(roomId)/promote/\(userId)"
        case .demoteInRoom(let roomId, let userId): return "/rooms/\(roomId)/demote/\(userId)"
        case .endRoom(let roomId): return "/rooms/\(roomId)/end"
        case .liveRecordings(let artistId):
            return "/live-recordings?artist_id=\(artistId)&limit=50"
        case .liveRecordingTracks(let recordingId):
            return "/live-recordings/\(recordingId)/tracks"

        // Feed
        case .feed: return "/feed"
        case .publicFeed: return "/feed/public"
        case .feedText: return "/feed/text"
        case .feedImage: return "/feed/image"
        case .feedVideo: return "/feed/video"
        case .feedMusic: return "/feed/music"
        case .deleteFeedPost(let type, let id): return "/feed/\(type)/\(id)"
        case .lyricSongs: return "/lyrics/songs"
        case .lyricsPage(let trackId): return "/lyrics/tracks/\(trackId)"
        case .annotateLine(let trackId): return "/lyrics/tracks/\(trackId)/annotations"
        case .recentBars: return "/lyrics/annotations"
        case .voteAnnotation(let id), .unvoteAnnotation(let id): return "/lyrics/annotations/\(id)/vote"
        case .deleteAnnotation(let id): return "/lyrics/annotations/\(id)"
        case .barPrompts: return "/lyrics/prompts"
        case .barPrompt(let id): return "/lyrics/prompts/\(id)"
        case .triviaToday: return "/trivia/today"
        case .triviaAnswer: return "/trivia/today/answer"
        case .triviaStats(let userId): return "/trivia/users/\(userId)/stats"
        case .notifications: return "/notifications"
        case .notificationsUnreadCount: return "/notifications/unread-count"
        case .markNotificationsRead: return "/notifications/read"
        case .registerPushDevice: return "/push/devices"
        case .removePushDevice(let token): return "/push/devices/\(token)"
        case .groups, .createGroup: return "/groups"
        case .groupsUnreadCount: return "/groups/unread-count"
        case .group(let id), .renameGroup(let id): return "/groups/\(id)"
        case .addGroupMembers(let id): return "/groups/\(id)/members"
        case .removeGroupMember(let groupId, let userId): return "/groups/\(groupId)/members/\(userId)"
        case .muteGroup(let id): return "/groups/\(id)/mute"
        case .groupMessages(let id), .sendGroupMessage(let id): return "/groups/\(id)/messages"
        case .markGroupRead(let id): return "/groups/\(id)/read"
        case .groupTrackSignature(let id): return "/groups/\(id)/track/signature"
        case .shareGroupTrack(let id), .removeGroupTrack(let id): return "/groups/\(id)/track"
        case .groupTrackStream(let groupId, let messageId): return "/groups/\(groupId)/messages/\(messageId)/stream"
        case .createSongComment: return "/song-comments"
        case .songCommentsForPost(let id): return "/song-comments/post/\(id)"
        case .songCommentsForAlbum(let id): return "/song-comments/album/\(id)"
        case .songCommentsForTrack(let id): return "/song-comments/track/\(id)"
        case .songCommentsForLive(let recordingId): return "/song-comments/live/\(recordingId)"
        case .blockUser(let userId): return "/moderation/block/\(userId)"
        case .unblockUser(let userId): return "/moderation/block/\(userId)"
        case .blockedUsers: return "/moderation/blocks"
        case .musicPersonality: return "/users/me/music-personality"
        case .musicPersonalityVisibility: return "/users/me/music-personality/visibility"
        case .stanCard(let userId): return "/communities/user/\(userId)/stan-card"
        case .myCrates: return "/crates/mine"
        case .myQuarterlyPicks: return "/quarterly-picks/me"
        case .reportContent: return "/moderation/report"

        // Image Posts
        case .imagePosts: return "/image-posts"
        case .createImagePost: return "/image-posts"
        case .deleteImagePost(let id): return "/image-posts/\(id)"

        // Videos
        case .videos: return "/videos"

        // Music
        case .upcomingReleases: return "/music/upcoming"

        // Profile List
        case .profileList: return "/profile/list"
        case .profileSuggestions: return "/profile/suggestions"
        case .searchUsers: return "/users/search"
        case .userProfileList(let userId): return "/profile/user/\(userId)"
        case .addToProfileList(let artistId): return "/profile/list/\(artistId)"
        case .removeFromProfileList(let artistId): return "/profile/list/\(artistId)"

        // Follows
        case .follow(let userId): return "/users/\(userId)/follow"
        case .unfollow(let userId): return "/users/\(userId)/unfollow"
        case .followers(let userId): return "/users/\(userId)/followers"
        case .following(let userId): return "/users/\(userId)/following"

        // Messages
        case .conversations: return "/messages/conversations"
        case .createConversation: return "/messages/conversations"
        case .conversationMessages(let id): return "/messages/conversations/\(id)"
        case .sendMessage(let conversationId): return "/messages/conversations/\(conversationId)"
        case .markConversationRead(let id): return "/messages/conversations/\(id)/read"
        case .unreadCount: return "/messages/unread-count"
        case .checkDM(let userId): return "/messages/check-dm/\(userId)"

        // Waitlist
        case .waitlistJoin: return "/waitlist/join"
        case .waitlistVerify: return "/waitlist/verify"

        // Events
        case .events: return "/events"
        case .createEvent: return "/events"
        case .deleteEvent(let id): return "/events/\(id)"
        case .eventsNearby: return "/events/nearby"
        case .signupStatus: return "/auth/signup-status"
        case .myInvites: return "/invites/me"
        case .invite(let code): return "/invites/\(code)"
        case .usernameAvailable: return "/auth/username-available"
        case .artistEmotes(let artistId): return "/artists/\(artistId)/emotes"
        case .event(let id): return "/events/\(id)"
        case .rsvpEvent(let id), .cancelRsvp(let id): return "/events/\(id)/rsvp"
        case .eventRsvps(let id): return "/events/\(id)/rsvps"
        case .decideRsvp(let eventId, let userId): return "/events/\(eventId)/rsvps/\(userId)"
        }
    }

    var requiresAuth: Bool {
        switch self {
        case .requestCode, .verifyCode, .waitlistJoin, .waitlistVerify,
             .albumPreview, .albumTracks, .artistSample, .liveRecordings, .liveRecordingTracks, .videos,
             .publicFeed, .newReleases, .lyricSongs, .lyricsPage, .recentBars,
             .barPrompts, .barPrompt, .triviaToday, .triviaAnswer, .triviaStats,
             .songCommentsForPost, .songCommentsForAlbum, .songCommentsForTrack, .songCommentsForLive,
             .eventsNearby, .event, .artistEmotes, .signupStatus, .usernameAvailable, .invite,
             .relatedArtists, .similarArtists:
            return false
        default:
            return true
        }
    }

    /// Public endpoints that still read the token when there is one — e.g.
    /// /videos is browsable signed-out, but signed-in viewers need it sent so
    /// blocks are respected and the Following tab works.
    var attachesAuthWhenAvailable: Bool {
        switch self {
        // Signed in, the lyrics pages hide blocked users' notes and mark
        // which notes you upvoted.
        case .videos, .lyricsPage, .recentBars, .barPrompt: return true
        // Trivia is open to guests; signed in, your answer counts toward a streak.
        case .triviaToday, .triviaAnswer: return true
        // Signed in, events show addresses kept for signed-in users and
        // approved guests, and your own RSVP.
        case .eventsNearby, .event: return true
        default: return false
        }
    }

    var method: HTTPMethod {
        switch self {
        case .requestCode, .verifyCode, .uploadProfileImage,
             .feedText, .feedImage, .feedVideo, .feedMusic,
             .createImagePost,
             .addToProfileList, .follow,
             .createConversation, .sendMessage,
             .waitlistJoin, .waitlistVerify, .createEvent,
             .blockUser, .reportContent, .musicPersonality,
             .roomToken, .createRoom, .promoteInRoom, .demoteInRoom, .endRoom,
             .annotateLine, .voteAnnotation, .createSongComment, .triviaAnswer,
             .rsvpEvent, .markNotificationsRead, .registerPushDevice,
             .createGroup, .addGroupMembers, .sendGroupMessage, .markGroupRead,
             .groupTrackSignature:
            return .POST

        case .shareGroupTrack:
            return .PUT

        case .markConversationRead, .musicPersonalityVisibility, .decideRsvp,
             .renameGroup, .muteGroup:
            return .PATCH

        case .deleteFeedPost, .deleteImagePost,
             .removeFromProfileList, .unfollow,
             .deleteEvent, .deleteAccount, .unblockUser,
             .unvoteAnnotation, .deleteAnnotation, .cancelRsvp, .removePushDevice,
             .removeGroupMember, .removeGroupTrack:
            return .DELETE

        default:
            return .GET
        }
    }
}
