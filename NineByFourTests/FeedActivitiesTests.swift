import Foundation
import Testing
@testable import NineByFour

// Feed activities: Bar of the week and daily trivia (nineByFourApi #212, #213).
// JSON shapes are the API's, from the local runs on 2026-12-30.

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

struct BarOfTheWeekDecodingTests {
    @Test func aPromptPostCarriesThePrompt() throws {
        let post = try decode(FeedPost.self, #"""
        {"id":90,"user_id":99,"post_type":"text","created_at":"2026-12-30T19:00:00Z","username":"StanBox",
         "content":"🎤 Bar of the week: Best opener","bar_prompt_id":4,"bar_prompt_title":"Best opener",
         "bar_prompt_ends_at":"2027-01-04T04:59:59.000Z","bar_prompt_entry_count":3,"lyric_annotation_id":null}
        """#)
        let prompt = try #require(post.barPrompt)
        #expect(prompt.id == 4 && prompt.title == "Best opener" && prompt.entryCount == 3)
        #expect(prompt.isOpen(now: FeedActivities.parseDate("2027-01-03T12:00:00Z")!))
        #expect(!prompt.isOpen(now: FeedActivities.parseDate("2027-01-05T00:00:00Z")!))
        #expect(post.lyricAnnotation == nil)
    }

    @Test func anEntryKnowsItsPromptAndWhetherItWon() throws {
        let post = try decode(FeedPost.self, #"""
        {"id":91,"user_id":4,"post_type":"text","created_at":"2026-12-30T19:00:00Z",
         "lyric_annotation_id":1,"lyric_line_text":"First line","lyric_body":"Sets the tone.",
         "lyric_prompt_id":4,"lyric_bar_of_week":true}
        """#)
        let a = try #require(post.lyricAnnotation)
        #expect(a.promptId == 4)
        #expect(a.barOfWeek == true)
        #expect(post.barPrompt == nil)
    }

    @Test func aPromptPageHasItsEntries() throws {
        let page = try decode(BarPromptPage.self, #"""
        {"id":4,"title":"Best opener","body":"Any genre.","starts_at":"2026-12-30T19:00:00Z",
         "ends_at":"2027-01-04T04:59:59.000Z","posted_at":"2026-12-30T19:00:00Z","post_id":90,
         "winner_annotation_id":null,"decided_at":null,"open":true,"entry_count":2,
         "entries":[{"id":1,"line_text":"First line","body":"x","vote_count":3,"prompt_id":4},
                    {"id":2,"line_text":"Other","body":"y","vote_count":1,"prompt_id":4}]}
        """#)
        #expect(page.prompt.open == true)
        #expect(page.entries.map(\.id) == [1, 2])
    }

    @Test func aSongWithoutLyricsHasItsBreakdownsGrouped() throws {
        let page = try decode(LyricsPage.self, #"""
        {"track_id":1,"title":"Opening Song","lines":[],"annotations":[],"detached":[
          {"id":1,"line_text":"First line!","body":"a"},{"id":2,"line_text":"first line","body":"b"}],
         "groups":[{"line_key":"first line","line_text":"First line!","annotations":[
          {"id":1,"line_text":"First line!","body":"a"},{"id":2,"line_text":"first line","body":"b"}]}]}
        """#)
        #expect(page.lines.isEmpty)
        #expect(page.groups.count == 1)
        #expect(page.groups[0].annotations.map(\.id) == [1, 2])
    }

    @Test func promptsCloseOnNewYorkTime() {
        #expect(FeedActivities.formatClose("2027-01-04T04:59:59.000Z") == "Sun, Jan 3, 11:59 PM ET")
        #expect(FeedActivities.formatClose(nil) == "")
    }
}

struct TriviaDecodingTests {
    @Test func aDayWithoutAQuestion() throws {
        let today = try decode(TriviaToday.self, #"{"question":null,"answered":null,"stats":null,"closes_at":"2026-12-31T05:00:00.000Z"}"#)
        #expect(today.question == nil)
    }

    @Test func todaysQuestionAndAnAnswer() throws {
        let today = try decode(TriviaToday.self, #"""
        {"question":{"id":1,"live_date":"2026-12-30","kind":"which_first","prompt":"Which of these Nas albums came out first?",
          "choices":["Life Is Good","Illmatic","Stillmatic","It Was Written"]},
         "answered":{"choice_index":1,"correct":true,"answer_index":1,"explanation":"Illmatic (1994).",
          "distribution":{"counts":[1,3,0,0],"total":4}},
         "stats":{"streak":3,"best_streak":5,"answered":9,"correct":6},"closes_at":"2026-12-31T05:00:00.000Z"}
        """#)
        #expect(today.question?.choices.count == 4)
        #expect(today.answered?.correct == true)
        #expect(today.answered?.distribution.percent(1) == 75)
        #expect(today.answered?.distribution.percent(9) == 0)
        #expect(today.stats == TriviaStats(streak: 3, bestStreak: 5, answered: 9, correct: 6))
    }
}

struct FeedActivityEndpointTests {
    @Test(arguments: [
        (APIEndpoint.barPrompts, "/lyrics/prompts", HTTPMethod.GET, false),
        (APIEndpoint.barPrompt(id: 4), "/lyrics/prompts/4", HTTPMethod.GET, false),
        (APIEndpoint.triviaToday, "/trivia/today", HTTPMethod.GET, false),
        (APIEndpoint.triviaAnswer, "/trivia/today/answer", HTTPMethod.POST, false),
        (APIEndpoint.triviaStats(userId: 5), "/trivia/users/5/stats", HTTPMethod.GET, false),
    ])
    func mapsToTheRightRoute(endpoint: APIEndpoint, path: String, method: HTTPMethod, auth: Bool) {
        #expect(endpoint.path == path)
        #expect(endpoint.method == method)
        #expect(endpoint.requiresAuth == auth)
    }

    @Test func triviaSendsYourTokenWhenThereIsOne() {
        #expect(APIEndpoint.triviaToday.attachesAuthWhenAvailable)
        #expect(APIEndpoint.triviaAnswer.attachesAuthWhenAvailable)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct TriviaRequestTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        @Test func answeringSendsTheQuestionAndChoice() async throws {
            StubURLProtocol.stub("POST", "/trivia/today/answer", status: 201, body: #"""
            {"choice_index":2,"correct":false,"answer_index":1,"explanation":"x","distribution":{"counts":[0,0,1,0],"total":1},
             "stats":{"streak":1,"best_streak":1,"answered":1,"correct":0}}
            """#)

            let result = try await TriviaAPI.answer(questionId: 7, choiceIndex: 2)

            #expect(!result.correct && result.stats?.streak == 1)
            let request = try #require(StubURLProtocol.requests.last)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            let data = try #require(request.httpBodyStream.map(readAll) ?? request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Int])
            #expect(json == ["question_id": 7, "choice_index": 2])
        }

        @Test func aSecondAnswerIsA409() async {
            StubURLProtocol.stub("POST", "/trivia/today/answer", status: 409, body: #"{"message":"You already answered today."}"#)
            await #expect {
                _ = try await TriviaAPI.answer(questionId: 7, choiceIndex: 0)
            } throws: { error in
                if case APIError.httpError(statusCode: 409, _) = error { return true }
                return false
            }
        }

        private func readAll(_ stream: InputStream) -> Data {
            stream.open(); defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            return data
        }
    }
}
