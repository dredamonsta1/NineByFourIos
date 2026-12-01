import Foundation

/// Catalog new releases as posts in the feed (Story 49). Same rules as the
/// web's mergeReleasesIntoFeed:
/// - only catalog releases: StanBox drops already arrive as album posts
/// - at most `maxReleases`, keeping the API's order (most-stanned first)
/// - each placed by its release day; the feed's own order is never re-sorted
/// - a fan's pinned drops stay on top
enum FeedMerge {
    static let maxReleases = 15

    static func mergeReleases(
        into feed: [FeedPost],
        releases: [NewRelease],
        max: Int = maxReleases,
        calendar: Calendar = .current
    ) -> [FeedPost] {
        let albumsInFeed = Set(feed.filter { $0.postType == .album }.compactMap(\.albumId))

        let toAdd: [(post: FeedPost, time: Date)] = releases
            .filter { $0.onStanbox != true && !albumsInFeed.contains($0.albumId) }
            .compactMap { release in
                guard let time = noon(of: release.releaseDay, calendar: calendar) else { return nil }
                return (post(from: release, at: time), time)
            }
            .prefix(max)
            .sorted { $0.time > $1.time }
        guard !toAdd.isEmpty else { return feed }

        var pinned = 0
        while pinned < feed.count, feed[pinned].postType == .album, feed[pinned].isFanDrop == true {
            pinned += 1
        }

        var out = Array(feed[..<pinned])
        var i = pinned
        for item in toAdd {
            while i < feed.count, (feed[i].createdAt.toDate() ?? .distantPast) >= item.time {
                out.append(feed[i])
                i += 1
            }
            out.append(item.post)
        }
        out.append(contentsOf: feed[i...])
        return out
    }

    /// Noon on the release day in the viewer's time zone, so a day-only date
    /// never lands on the day before when compared with post timestamps.
    static func noon(of day: String?, calendar: Calendar = .current) -> Date? {
        guard let day else { return nil }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static func post(from release: NewRelease, at time: Date) -> FeedPost {
        var post = FeedPost(
            id: release.albumId,
            userId: 0,
            postType: .release,
            createdAt: isoFormatter.string(from: time)
        )
        post.albumId = release.albumId
        post.albumName = release.albumName
        post.albumImageUrl = release.albumImageUrl
        post.releaseType = release.releaseType
        post.releaseDate = release.releaseDay
        post.artistId = release.artistId
        post.artistName = release.artistName
        post.artistImageUrl = release.artistImageUrl
        return post
    }
}
