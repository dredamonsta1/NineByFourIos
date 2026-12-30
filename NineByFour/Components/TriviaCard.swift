import SwiftUI

enum TriviaAPI {
    static func today() async throws -> TriviaToday {
        try await APIClient.shared.request(endpoint: .triviaToday)
    }

    static func answer(questionId: Int, choiceIndex: Int) async throws -> TriviaResult {
        try await APIClient.shared.request(
            endpoint: .triviaAnswer,
            body: TriviaAnswerBody(questionId: questionId, choiceIndex: choiceIndex)
        )
    }

    static func stats(userId: Int) async throws -> TriviaStats {
        try await APIClient.shared.request(endpoint: .triviaStats(userId: userId))
    }
}

/// Today's trivia at the top of the feed (guests too). One tap answers it;
/// then it shrinks to the result and the streak so it doesn't push the feed
/// down. Nothing shows on a day without a question or when the API fails.
struct TriviaCard: View {
    let isSignedIn: Bool
    var onSignUp: (() -> Void)?

    @State private var question: TriviaQuestion?
    @State private var result: TriviaResult?
    @State private var stats: TriviaStats?
    @State private var saving = false
    @State private var error: String?
    @State private var showBreakdown = false

    var body: some View {
        // Always a view, even before loading: SwiftUI never runs .task on an
        // empty Group, so the card would never load.
        ZStack {
            if let question {
                VStack(alignment: .leading, spacing: result == nil ? 10 : 6) {
                    if let result {
                        answered(question, result)
                    } else {
                        unanswered(question)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.Theme.bgCard)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.Theme.borderDefault, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Daily trivia")
                .padding(.bottom, 8)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task(id: isSignedIn) { await load() }
    }

    @ViewBuilder
    private func unanswered(_ q: TriviaQuestion) -> some View {
        HStack {
            Text("DAILY TRIVIA")
                .font(.caption2.bold())
                .foregroundStyle(Color.Theme.accentLight)
            Spacer()
            if let streak = stats?.streak, streak > 0 {
                Text("🔥 \(streak)").font(.caption.bold()).foregroundStyle(Color.Theme.contrast)
            }
        }
        Text(q.prompt)
            .font(.headline)
            .foregroundStyle(Color.Theme.textBright)
            .fixedSize(horizontal: false, vertical: true)
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(Array(q.choices.enumerated()), id: \.offset) { index, choice in
                Button {
                    Task { await answer(q, index) }
                } label: {
                    Text(choice)
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.Theme.bgInput)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.Theme.borderDefault, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .disabled(saving)
            }
        }
        if let error {
            Text(error).font(.caption).foregroundStyle(Color.Theme.error)
        }
        Text("One answer, no changing it. New question at midnight ET.")
            .font(.caption2)
            .foregroundStyle(Color.Theme.textSecondary)
    }

    @ViewBuilder
    private func answered(_ q: TriviaQuestion, _ r: TriviaResult) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(r.correct ? "✓ Right" : "✗ It was \(q.choices[safe: r.answerIndex] ?? "")")
                .font(.subheadline.bold())
                .foregroundStyle(r.correct ? Color.Theme.contrast : Color.Theme.error)
            Spacer()
            if let stats {
                Text("🔥 \(stats.streak)-day streak").font(.caption.bold()).foregroundStyle(Color.Theme.contrast)
            } else if !isSignedIn {
                if let onSignUp {
                    Button("Sign up to keep a streak", action: onSignUp)
                        .font(.caption.bold())
                        .foregroundStyle(Color.Theme.accentLight)
                } else {
                    Text("Sign up to keep a streak")
                        .font(.caption.bold())
                        .foregroundStyle(Color.Theme.accentLight)
                }
            }
        }
        if let explanation = r.explanation, !explanation.isEmpty {
            Text(explanation)
                .font(.footnote)
                .foregroundStyle(Color.Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if r.distribution.total > 0 {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(q.choices.enumerated()), id: \.offset) { index, choice in
                        HStack(spacing: 8) {
                            Text(choice + (index == r.choiceIndex ? " (you)" : ""))
                                .font(.caption)
                                .foregroundStyle(Color.Theme.textPrimary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.Theme.borderDefault)
                                    Capsule()
                                        .fill(index == r.answerIndex ? Color.Theme.contrast : Color.Theme.accent)
                                        .frame(width: geo.size.width * CGFloat(r.distribution.percent(index)) / 100)
                                }
                            }
                            .frame(width: 70, height: 6)
                            Text("\(r.distribution.percent(index))%")
                                .font(.caption2)
                                .foregroundStyle(Color.Theme.textSecondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }
                .padding(.top, 4)
            } label: {
                Text(r.distribution.total == 1 ? "How 1 fan answered" : "How \(r.distribution.total) fans answered")
                    .font(.caption)
                    .foregroundStyle(Color.Theme.textSecondary)
            }
            .tint(Color.Theme.textSecondary)
        }
    }

    @MainActor
    private func load() async {
        guard let today = try? await TriviaAPI.today() else { return }
        question = today.question
        result = today.answered
        stats = today.stats
    }

    @MainActor
    private func answer(_ q: TriviaQuestion, _ index: Int) async {
        guard !saving, result == nil else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            let r = try await TriviaAPI.answer(questionId: q.id, choiceIndex: index)
            result = r
            if let s = r.stats { stats = s }
        } catch APIError.httpError(statusCode: 409, _) {
            // Answered on another device, or the day just turned over: reload.
            await load()
        } catch {
            self.error = "Couldn't save your answer. Try again."
        }
    }
}

/// A Bar of the week prompt in the feed, drawn in place of the post's text.
struct BarPromptCard: View {
    let prompt: BarPrompt
    var onOpen: ((Int) -> Void)?

    var body: some View {
        let open = prompt.isOpen()
        let entries = prompt.entryCount ?? 0
        VStack(alignment: .leading, spacing: 6) {
            Text("🎤 BAR OF THE WEEK")
                .font(.caption2.bold())
                .foregroundStyle(Color.Theme.accentLight)
            Text(prompt.title)
                .font(.headline)
                .foregroundStyle(Color.Theme.textBright)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(entries) \(entries == 1 ? "entry" : "entries") · \(open ? "closes \(FeedActivities.formatClose(prompt.endsAt))" : "closed")")
                .font(.caption)
                .foregroundStyle(Color.Theme.textSecondary)
            Button {
                onOpen?(prompt.id)
            } label: {
                Text(open ? "Enter or vote" : "See the entries")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.Theme.contrast)
                    .foregroundStyle(Color.Theme.bgBase)
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled(onOpen == nil)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.Theme.bgInput)
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.Theme.contrast).frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// "🔥 4-day trivia streak" under a profile's name, once they've played.
struct TriviaStreakPill: View {
    let userId: Int
    @State private var stats: TriviaStats?

    var body: some View {
        ZStack {
            if let stats, stats.answered > 0 {
                Text("🔥 \(stats.streak)-day trivia streak")
                    .font(.caption.bold())
                    .foregroundStyle(Color.Theme.contrast)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.Theme.bgCard))
                    .accessibilityLabel("Trivia streak \(stats.streak) days, best \(stats.bestStreak), \(stats.correct) of \(stats.answered) right")
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task(id: userId) { stats = try? await TriviaAPI.stats(userId: userId) }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
