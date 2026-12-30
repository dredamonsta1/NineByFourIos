import Foundation

// Feed activities: Bar of the week (weekly prompts that breakdowns enter)
// and daily artist trivia. The API runs both on New York time.

/// A Bar of the week prompt (GET /lyrics/prompts, /lyrics/prompts/:id, and
/// the prompt post's fields in the feed).
struct BarPrompt: Codable, Identifiable, Sendable, Hashable {
    let id: Int
    let title: String
    var body: String?
    var endsAt: String?
    var entryCount: Int?
    /// Posted and still taking entries.
    var open: Bool?
    var winnerAnnotationId: Int?
    var decidedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, body, open
        case endsAt = "ends_at"
        case entryCount = "entry_count"
        case winnerAnnotationId = "winner_annotation_id"
        case decidedAt = "decided_at"
    }

    init(id: Int, title: String, body: String? = nil, endsAt: String? = nil, entryCount: Int? = nil,
         open: Bool? = nil, winnerAnnotationId: Int? = nil, decidedAt: String? = nil) {
        self.id = id
        self.title = title
        self.body = body
        self.endsAt = endsAt
        self.entryCount = entryCount
        self.open = open
        self.winnerAnnotationId = winnerAnnotationId
        self.decidedAt = decidedAt
    }

    /// Open by the clock when the server didn't say (feed posts carry only ends_at).
    func isOpen(now: Date = Date()) -> Bool {
        if let open { return open }
        guard let end = endsAt.flatMap(FeedActivities.parseDate) else { return false }
        return end > now
    }
}

/// GET /lyrics/prompts/:id: the prompt and its entries, most votes first.
struct BarPromptPage: Decodable, Sendable {
    let prompt: BarPrompt
    let entries: [LyricAnnotation]

    init(from decoder: Decoder) throws {
        prompt = try BarPrompt(from: decoder)
        let c = try decoder.container(keyedBy: Keys.self)
        entries = (try c.decodeIfPresent(LossyArray<LyricAnnotation>.self, forKey: .entries))?.elements ?? []
    }

    private enum Keys: String, CodingKey { case entries }
}

// MARK: - Trivia

struct TriviaQuestion: Codable, Identifiable, Sendable, Equatable {
    let id: Int
    let liveDate: String
    let kind: String
    let prompt: String
    let choices: [String]

    enum CodingKeys: String, CodingKey {
        case id, kind, prompt, choices
        case liveDate = "live_date"
    }
}

struct TriviaDistribution: Codable, Sendable, Equatable {
    let counts: [Int]
    let total: Int

    func percent(_ index: Int) -> Int {
        guard total > 0, counts.indices.contains(index) else { return 0 }
        return Int((Double(counts[index]) / Double(total) * 100).rounded())
    }
}

struct TriviaStats: Codable, Sendable, Equatable {
    let streak: Int
    let bestStreak: Int
    let answered: Int
    let correct: Int

    enum CodingKeys: String, CodingKey {
        case streak, answered, correct
        case bestStreak = "best_streak"
    }
}

/// The result after answering (also what a 409 "already answered" carries).
struct TriviaResult: Codable, Sendable, Equatable {
    let choiceIndex: Int
    let correct: Bool
    let answerIndex: Int
    var explanation: String?
    let distribution: TriviaDistribution
    var stats: TriviaStats?

    enum CodingKeys: String, CodingKey {
        case correct, explanation, distribution, stats
        case choiceIndex = "choice_index"
        case answerIndex = "answer_index"
    }
}

/// GET /trivia/today. `question` is nil on a day without one.
struct TriviaToday: Codable, Sendable {
    var question: TriviaQuestion?
    var answered: TriviaResult?
    var stats: TriviaStats?
}

struct TriviaAnswerBody: Encodable, Sendable {
    let questionId: Int
    let choiceIndex: Int

    enum CodingKeys: String, CodingKey {
        case questionId = "question_id"
        case choiceIndex = "choice_index"
    }
}

enum FeedActivities {
    /// Server timestamps, with or without fractional seconds.
    static func parseDate(_ s: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }

    /// "Sun, Jan 3, 11:59 PM ET": prompts close on New York time.
    static func formatClose(_ iso: String?) -> String {
        guard let iso, let date = parseDate(iso) else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/New_York")
        f.dateFormat = "EEE, MMM d, h:mm a"
        return "\(f.string(from: date)) ET"
    }
}
