import Foundation

/// Live reactions in rooms (Story 62): tap an emoji and it floats up over
/// the stage for everyone in the room. Same message and rules as the web
/// room (9by4app src/components/Rooms/roomReactions.js):
///
/// - only these emojis are shown; anything else is dropped
/// - each person can send a few a second, enforced on receipt too, so a
///   modified client can't flood everyone's screen
/// - nothing is stored; a reaction only exists while it floats
/// - blocked people's reactions are dropped with the rest of their messages
enum RoomReactions {
    static let all = ["🔥", "❤️", "😂", "👏", "🙌", "💯"]

    /// At most `rateLimit` reactions per person in `rateWindow` seconds.
    static let rateLimit = 4
    static let rateWindow: TimeInterval = 1

    /// How long a reaction floats before it's removed.
    static let floatSeconds: TimeInterval = 2.6

    /// Most reactions on screen at once; the oldest go first.
    static let maxOnScreen = 40
}

/// One reaction floating over the stage.
struct FloatingReaction: Identifiable, Equatable {
    let id = UUID()
    var emoji: String?
    /// The host's custom emote instead of an emoji (Story 62b).
    var emote: ArtistEmote? = nil
    /// Horizontal position, 0...1 across the stage.
    let x: Double
    let isMine: Bool
}

/// A per-key sliding-window limiter: `allow(_:at:)` is true for at most
/// `limit` calls per `window` seconds for each key.
struct RoomRateLimiter {
    let limit: Int
    let window: TimeInterval
    private var hits: [String: [Date]] = [:]

    init(limit: Int = RoomReactions.rateLimit, window: TimeInterval = RoomReactions.rateWindow) {
        self.limit = limit
        self.window = window
    }

    mutating func allow(_ key: String, at now: Date = Date()) -> Bool {
        var recent = (hits[key] ?? []).filter { now.timeIntervalSince($0) < window }
        guard recent.count < limit else {
            hits[key] = recent
            return false
        }
        recent.append(now)
        hits[key] = recent
        return true
    }
}

/// Story 62b: ":code:" in chat becomes the host's emote. Only codes the host
/// has; anything else stays text.
enum ChatEmotes {
    enum Part: Equatable {
        case text(String)
        case emote(ArtistEmote)
    }

    static func split(_ text: String, emotes: [ArtistEmote]) -> [Part] {
        guard !emotes.isEmpty, let regex = try? NSRegularExpression(pattern: ":([A-Za-z0-9_]{2,20}):") else { return [.text(text)] }
        let byCode = Dictionary(emotes.map { ($0.code, $0) }, uniquingKeysWith: { a, _ in a })
        var parts: [Part] = []
        var last = text.startIndex
        let ns = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let whole = Range(match.range, in: text), let codeRange = Range(match.range(at: 1), in: text),
                  let emote = byCode[text[codeRange].lowercased()] else { continue }
            if last < whole.lowerBound { parts.append(.text(String(text[last..<whole.lowerBound]))) }
            parts.append(.emote(emote))
            last = whole.upperBound
        }
        if last < text.endIndex { parts.append(.text(String(text[last...]))) }
        return parts.isEmpty ? [.text(text)] : parts
    }
}
