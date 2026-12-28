import Foundation
import Testing
@testable import NineByFour

// Story 43: while Gemini is down the API answers 503 "taking a break".
// The card shows those words instead of a general failure.

struct PersonalityErrorTextTests {
    @Test func showsTheServersWordsWhileGeminiIsDown() {
        let error = APIError.httpError(statusCode: 503, message: "Music Personality is taking a break. Try again in a little while.")
        #expect(PersonalityErrorText.message(for: error) == "Music Personality is taking a break. Try again in a little while.")
    }

    @Test func usesTheGeneralLineOtherwise() {
        #expect(PersonalityErrorText.message(for: APIError.httpError(statusCode: 500, message: "Failed to analyze music personality.")) == PersonalityErrorText.general)
        #expect(PersonalityErrorText.message(for: APIError.httpError(statusCode: 503, message: "Unknown error")) == PersonalityErrorText.general)
        #expect(PersonalityErrorText.message(for: APIError.networkError) == PersonalityErrorText.general)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct PersonalityUnavailableTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        @Test func aReal503ReachesTheCardAsTheServersMessage() async {
            StubURLProtocol.stub("POST", "/users/me/music-personality", status: 503,
                                 body: #"{"message":"Music Personality is taking a break. Try again in a little while."}"#)
            do {
                let _: PersonalityResponse = try await APIClient.shared.request(
                    endpoint: .musicPersonality,
                    body: PersonalityRequest(artists: [.init(artist_name: "MOJO", genre: nil)])
                )
                Issue.record("expected a failure")
            } catch {
                #expect(PersonalityErrorText.message(for: error) == "Music Personality is taking a break. Try again in a little while.")
            }
        }
    }
}
